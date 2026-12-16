// The cheatsheet's threads: a counter that reads under its lock, lets go, then writes.
import Proptastic
import ProptasticSync
import Synchronization
import Testing

/// Hands out numbers, one more than the last: it reads under its lock, lets go, then writes.
final class Counter: Sendable {
  private let lock: ProptasticSync.Mutex<Void>
  private let count = Synchronization.Atomic<UInt64>(0)

  /// A counter at zero, guarded by `lock`.
  init(_ lock: consuming ProptasticSync.Mutex<Void>) {
    self.lock = lock
  }

  /// The next number, one more than the last.
  func next() -> UInt64 {
    let seen = lock.withLock { _ in count.load(ordering: .sequentiallyConsistent) }
    return lock.withLock { _ in
      count.store(seen + 1, ordering: .sequentiallyConsistent)
      return seen + 1
    }
  }
}

// snippet: cheatsheet-threads
func aCounter() -> Steps<Counter> {
  steps { Counter(lock("counter")) }
    .step("next") { counter in record(counter.next()) }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the cheatsheet shows the failure"))
struct CheatsheetThreadsTests {
  // snippet: cheatsheet-threads-check
  @Test func eachNextIsNew() async {
    await forAll(aCounter()).threads(2).check()
  }
  // end snippet
}
