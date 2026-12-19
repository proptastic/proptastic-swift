import Synchronization

/// The standard library's `Synchronization.Mutex`, which steps on threads see: `withLock` reads
/// and works as its, and anywhere but on a schedule it's that lock. On a schedule, taking it is a
/// point where another thread may go on, and a thread asking for it while another holds it waits
/// while another runs. It isn't reentrant: taking it again on the thread that holds it is, on a
/// schedule, a deadlock, which proptastic finds and names. A failure names it by where it was
/// made, `Mutex made at Bank/Account.swift:9`.
///
/// ```swift
/// #if PROPTASTIC
///   import ProptasticSync
/// #else
///   import Synchronization
/// #endif
///
/// let count = Mutex(0)
/// count.withLock { count in count += 1 }
/// #expect(count.withLock { count in count } == 1)
/// ```
public struct Mutex<Value: ~Copyable>: ~Copyable, @unchecked Sendable {
  /// What a schedule calls it.
  @_spi(Points) public let name: LockName
  /// The lock it takes off a schedule, and on one for code outside it.
  private let real = Synchronization.Mutex(())
  /// What it guards, kept apart from its lock: when a schedule is over, a thread finishing its
  /// step goes on without the lock a thread left waiting may hold.
  private let storage: Storage<Value>

  /// A lock guarding `initialValue`, named by where it's made, `Mutex made at
  /// Bank/Account.swift:9`: `fileID` and `line` are the caller's.
  public init(
    _ initialValue: consuming sending Value, fileID: String = #fileID, line: Int = #line
  ) {
    self.init(initialValue, name: LockName(.made("Mutex", fileID: fileID, line: line)))
  }

  /// A lock guarding `initialValue`, called `name`.
  @_spi(Points)
  public init(_ initialValue: consuming sending Value, name: LockName) {
    self.name = name
    storage = Storage(initialValue)
  }

  /// Takes the lock, waiting while another thread holds it, and gives `body` what it guards: what
  /// `body` returns. On a schedule, a point first, and the wait is the schedule's.
  public borrowing func withLock<Result: ~Copyable, E: Error>(
    _ body: (inout sending Value) throws(E) -> sending Result
  ) throws(E) -> sending Result {
    guard let points = Scheduling.current else { return try guarded(body) }
    defer { _ = points.unlock(name) }
    guard points.lock(name) == .held else { return try body(&storage.value) }
    return try guarded(body)
  }

  /// Takes the lock if no thread holds it, without waiting, and gives `body` what it guards: what
  /// `body` returns, or nil when another thread holds it. On a schedule, a point first.
  public borrowing func withLockIfAvailable<Result: ~Copyable, E: Error>(
    _ body: (inout sending Value) throws(E) -> sending Result
  ) throws(E) -> sending Result? {
    guard let points = Scheduling.current else {
      return try real.withLockIfAvailable { _ throws(E) -> sending Result in
        try body(&storage.value)
      }
    }
    switch points.tryLock(name) {
    case .busy: return nil
    case .over: return try body(&storage.value)
    case .held:
      defer { _ = points.unlock(name) }
      return try guarded(body)
    }
  }

  /// `body` given what it guards, its own lock held.
  private borrowing func guarded<Result: ~Copyable, E: Error>(
    _ body: (inout sending Value) throws(E) -> sending Result
  ) throws(E) -> sending Result {
    try real.withLock { _ throws(E) -> sending Result in try body(&storage.value) }
  }
}

/// What a lock guards.
final class Storage<Value: ~Copyable>: @unchecked Sendable {
  var value: Value

  init(_ value: consuming Value) {
    self.value = value
  }
}
