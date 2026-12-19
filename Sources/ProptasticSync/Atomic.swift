import Synchronization

/// The standard library's `Synchronization.Atomic`, which steps on threads see: each operation is
/// a point first on a schedule, named by where it's called, `paused before it loads at
/// Bank/Counter.swift:12`, so another thread may go on between a load and the store after it.
///
/// It reads as the standard library's, orderings and all, but a lock is beneath it, not a
/// processor's atomic instruction: the standard library's need each ordering spelled out where
/// it's called, which a stand-in passing them on can't. So every operation is as strong as
/// `.sequentiallyConsistent`, whatever ordering it's given. On a schedule that changes nothing, as
/// only one thread runs at a time; off one, it's slower than the standard library's, and never
/// lets a thread see writes out of the order they were made.
///
/// ```swift
/// let count = Atomic(0)
/// count.wrappingAdd(1, ordering: .relaxed)
/// #expect(count.load(ordering: .relaxed) == 1)
/// ```
public struct Atomic<Value: AtomicRepresentable>: ~Copyable, @unchecked Sendable {
  /// The lock its value is held under.
  private let lock = Synchronization.Mutex(())
  private let storage: Storage<Value>

  /// One holding `initialValue`.
  public init(_ initialValue: consuming Value) {
    storage = Storage(initialValue)
  }

  /// What it holds: `loads` on a schedule.
  public borrowing func load(
    ordering: AtomicLoadOrdering, fileID: String = #fileID, line: Int = #line
  ) -> Value {
    point("loads", fileID, line)
    return lock.withLock { _ in storage.value }
  }

  /// Holds `desired`: `stores` on a schedule.
  public borrowing func store(
    _ desired: consuming Value, ordering: AtomicStoreOrdering, fileID: String = #fileID,
    line: Int = #line
  ) {
    point("stores", fileID, line)
    lock.withLock { [desired] _ in storage.value = desired }
  }

  /// Holds `desired`, giving what it held: `exchanges` on a schedule.
  @discardableResult
  public borrowing func exchange(
    _ desired: consuming Value, ordering: AtomicUpdateOrdering, fileID: String = #fileID,
    line: Int = #line
  ) -> Value {
    update("exchanges", at: Place(fileID: fileID, line: line)) { [desired] _ in desired }.oldValue
  }

  /// Holds what `next` makes of what it holds: what it held, and holds now. One point on a
  /// schedule, before it, as what `verb` says.
  borrowing func update(_ verb: String, at place: Place, _ next: (Value) -> Value)
    -> (oldValue: Value, newValue: Value)
  {
    point(verb, place.fileID, place.line)
    return lock.withLock { _ in
      let old = storage.value
      storage.value = next(old)
      return (old, storage.value)
    }
  }
}

extension Atomic where Value: Equatable {
  /// Holds `desired` if it holds `expected`: whether it did, and what it held. `compares and
  /// exchanges` on a schedule.
  public borrowing func compareExchange(
    expected: consuming Value, desired: consuming Value, ordering: AtomicUpdateOrdering,
    fileID: String = #fileID, line: Int = #line
  ) -> (exchanged: Bool, original: Value) {
    exchanged(expected, desired, at: Place(fileID: fileID, line: line))
  }

  /// Holds `desired` if it holds `expected`, with an ordering for each way it goes: whether it
  /// did, and what it held. `compares and exchanges` on a schedule.
  public borrowing func compareExchange(
    expected: consuming Value, desired: consuming Value, successOrdering: AtomicUpdateOrdering,
    failureOrdering: AtomicLoadOrdering, fileID: String = #fileID, line: Int = #line
  ) -> (exchanged: Bool, original: Value) {
    exchanged(expected, desired, at: Place(fileID: fileID, line: line))
  }

  /// Holds `desired` if it holds `expected`: whether it did, and what it held. The standard
  /// library's may fail when it holds `expected`; this one never does. `compares and exchanges`
  /// on a schedule.
  public borrowing func weakCompareExchange(
    expected: consuming Value, desired: consuming Value, ordering: AtomicUpdateOrdering,
    fileID: String = #fileID, line: Int = #line
  ) -> (exchanged: Bool, original: Value) {
    exchanged(expected, desired, at: Place(fileID: fileID, line: line))
  }

  /// Holds `desired` if it holds `expected`, a point before it.
  private borrowing func exchanged(_ expected: Value, _ desired: Value, at place: Place)
    -> (exchanged: Bool, original: Value)
  {
    let (old, _) = update("compares and exchanges", at: place) { value in
      value == expected ? desired : value
    }
    return (old == expected, old)
  }
}

/// Where an operation is called: `#fileID` and `#line`.
struct Place {
  let fileID: String
  let line: Int
}

/// A point before what `verb` says at `fileID:line` on the calling thread's schedule, if it's on
/// one: `stores at Bank/Counter.swift:12`.
func point(_ verb: String, _ fileID: String, _ line: Int) {
  Scheduling.current?.point("\(verb) at \(fileID):\(line)")
}
