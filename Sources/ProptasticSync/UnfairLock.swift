import Foundation

/// A lock that reads as Apple's ``OSAllocatedUnfairLock`` in `os`, which steps on threads see, so
/// code written for it swaps it in under `#if PROPTASTIC` as it swaps ``Mutex``: `withLock`,
/// `withLockIfAvailable` and their `Unchecked` forms, and, for a lock guarding nothing, `lock()`,
/// `unlock()` and `lockIfAvailable()`. Off a schedule it's a plain lock, a Foundation `NSLock`, on
/// every platform, as `os` is Apple's alone. On one, taking it is a point where another thread may
/// go on, and a thread asking for it while another holds it waits while another runs. It isn't
/// reentrant. A failure names it by where it was made, `OSAllocatedUnfairLock made at
/// Bank/Account.swift:9`.
public struct OSAllocatedUnfairLock<State>: @unchecked Sendable {
  private let guarded: Guarded<State>

  /// What a schedule calls it.
  @_spi(Points) public var name: LockName { guarded.name }

  /// A lock guarding `initialState`, which may not be `Sendable`.
  public init(uncheckedState initialState: State, fileID: String = #fileID, line: Int = #line) {
    guarded = Guarded(
      initialState, LockName(.made("OSAllocatedUnfairLock", fileID: fileID, line: line)))
  }

  /// A lock guarding `initialState`.
  public init(initialState: State, fileID: String = #fileID, line: Int = #line)
  where State: Sendable {
    self.init(uncheckedState: initialState, fileID: fileID, line: line)
  }

  /// Takes the lock, waiting while another thread holds it, and gives `body` what it guards: what
  /// `body` returns. On a schedule, a point first, and the wait is the schedule's.
  public func withLockUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R {
    guarded.lock()
    defer { guarded.unlock() }
    return try body(&guarded.state)
  }

  /// `withLockUnchecked`, for a `body` that may run on another thread.
  public func withLock<R: Sendable>(_ body: @Sendable (inout State) throws -> R) rethrows -> R {
    try withLockUnchecked(body)
  }

  /// Takes the lock if no thread holds it, without waiting, and gives `body` what it guards: what
  /// `body` returns, or nil when another thread holds it. On a schedule, a point first.
  public func withLockIfAvailableUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R? {
    guard guarded.lockIfAvailable() else { return nil }
    defer { guarded.unlock() }
    return try body(&guarded.state)
  }

  /// `withLockIfAvailableUnchecked`, for a `body` that may run on another thread.
  public func withLockIfAvailable<R: Sendable>(
    _ body: @Sendable (inout State) throws -> R
  ) rethrows -> R? {
    try withLockIfAvailableUnchecked(body)
  }
}

extension OSAllocatedUnfairLock where State == () {
  /// A lock guarding nothing.
  public init(fileID: String = #fileID, line: Int = #line) {
    self.init(uncheckedState: (), fileID: fileID, line: line)
  }

  /// Takes the lock, waiting while another thread holds it. On a schedule, a point first, and the
  /// wait is the schedule's.
  public func lock() {
    guarded.lock()
  }

  /// Lets the lock go.
  public func unlock() {
    guarded.unlock()
  }

  /// Takes the lock if no thread holds it, without waiting: whether it did. On a schedule, a point
  /// first.
  public func lockIfAvailable() -> Bool {
    guarded.lockIfAvailable()
  }
}

/// What a lock guards, its own lock, and what a schedule calls it.
private final class Guarded<State>: @unchecked Sendable {
  var state: State
  let name: LockName
  private let real = NSLock()

  init(_ state: State, _ name: LockName) {
    self.state = state
    self.name = name
  }

  /// Takes the lock, the schedule's first when there's one, then its own, unless the schedule is
  /// over, when a thread finishing its step goes on without.
  func lock() {
    if let points = Scheduling.current, points.lock(name) == .over { return }
    real.lock()
  }

  /// Takes the lock if it's free: whether it did.
  func lockIfAvailable() -> Bool {
    guard let points = Scheduling.current else { return real.try() }
    let taken = points.tryLock(name)
    if taken == .held { real.lock() }
    return taken != .busy
  }

  /// Lets the lock go: the schedule's when there's one, and its own unless the schedule says this
  /// thread didn't hold it, as one that went on without it when the schedule was over didn't.
  func unlock() {
    if let points = Scheduling.current, !points.unlock(name) { return }
    real.unlock()
  }
}
