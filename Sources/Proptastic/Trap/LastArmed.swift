import Synchronization

/// The try armed last in a process, while it runs: what the signal handler puts a signal the
/// process sent itself down to, when the thread the signal reaches has no try of its own. Darwin's
/// `raise` and `abort` send one to the process from a worker thread, as Swift's tasks run on, so
/// it can reach any thread. A guess, then: with tries running at once in tests side by side, the
/// try armed last can be another test's, and the crash is named after it. Read without a lock, as
/// a signal handler may. Unchecked: the atomic
/// holds a pointer, which Swift doesn't call `Sendable`, but only ever loads and stores it whole.
final class LastArmed: @unchecked Sendable {
  private let atomic = Atomic<UnsafeMutableRawPointer?>(nil)

  /// The try armed last, nil once it has run.
  var armed: UnsafeMutableRawPointer? { atomic.load(ordering: .acquiring) }

  /// `armed` runs now.
  func arm(_ armed: UnsafeMutableRawPointer) {
    atomic.store(armed, ordering: .releasing)
  }

  /// `armed` has run: none is armed last, unless another was armed since.
  func disarm(_ armed: UnsafeMutableRawPointer) {
    _ = atomic.compareExchange(expected: armed, desired: nil, ordering: .releasing)
  }
}
