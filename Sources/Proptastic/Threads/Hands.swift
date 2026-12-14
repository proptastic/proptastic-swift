import Foundation
import Synchronization

/// A thread of proptastic's own that steps on threads run on, kept for the next schedule once one
/// is over, as starting a thread for each of up to 1,000 schedules a try would be slow.
///
/// It's a task executor, and each job it's given runs in a task that prefers it: a task copies the
/// running test's task-locals, so a step's `#expect` reaches the try that runs it, and `Test.current`
/// is the test's, as on the test's own task; and the task's work runs on this thread alone, which
/// may wait for its turn as long as the schedule says, as a thread of Swift's cooperative pool
/// mustn't. Its jobs run one after another, so a job given before the last one ended runs once it
/// has.
final class Hand: TaskExecutor, @unchecked Sendable {
  /// What it's to run, under its lock.
  private let queue = NSCondition()
  private var queued: [UnownedJob] = []
  /// The thread it is: told apart from another by its identity.
  private(set) var thread = Thread()

  init() {
    thread = Thread { [self] in serve() }
    thread.name = "proptastic"
    thread.start()
  }

  /// Runs the jobs enqueued on it, one at a time, for as long as the process does.
  private func serve() {
    while true {
      let job = queue.withLock {
        while queued.isEmpty { queue.wait() }
        return queued.removeFirst()
      }
      job.runSynchronously(on: asUnownedTaskExecutor())
    }
  }

  func enqueue(_ job: consuming ExecutorJob) {
    let job = UnownedJob(job)
    queue.withLock {
      queued.append(job)
      queue.signal()
    }
  }

  /// Runs `job` on this thread, in a task that prefers it.
  func give(_ job: @escaping @Sendable () -> Void) {
    Task(executorPreference: self) { job() }
  }
}

/// The threads no schedule is using.
final class Hands: Sendable {
  /// The pool every property's schedules take their threads from.
  static let shared = Hands()

  private let idle = Mutex<[Hand]>([])

  /// How many threads it holds.
  var count: Int { idle.withLock { idle in idle.count } }

  /// `count` threads for a schedule: idle ones, then new ones.
  func hands(_ count: Int) -> [Hand] {
    let kept = idle.withLock { idle in
      let kept = idle.suffix(count)
      idle.removeLast(kept.count)
      return Array(kept)
    }
    return kept + (kept.count..<count).map { _ in Hand() }
  }

  /// The threads of a schedule that's over, kept for the next, but those `left`: a thread that
  /// doesn't come back can't be stopped, so it's left running, and given nothing more, as are
  /// those left waiting with it.
  func kept(_ hands: [Hand], left: Set<Int>) {
    let back = hands.indices.filter { index in !left.contains(index) }.map { index in hands[index] }
    idle.withLock { idle in idle += back }
  }
}

/// How many seconds `duration` is.
func seconds(_ duration: Duration) -> TimeInterval {
  let (whole, fraction) = duration.components
  return TimeInterval(whole) + TimeInterval(fraction) / 1e18
}
