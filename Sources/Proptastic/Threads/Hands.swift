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
  private var queued: [Work] = []
  /// Whether it's to end once it has run what it was given.
  private var retired = false

  /// What it runs: a job of a task that prefers it, or a closure of its own, outside any task.
  private enum Work {
    case job(UnownedJob)
    case plain(@Sendable () -> Void)
  }
  /// The thread it is: told apart from another by its identity.
  private(set) var thread = Thread()

  init() {
    thread = Thread { [self] in serve() }
    thread.name = "proptastic"
    thread.start()
  }

  /// Runs the jobs enqueued on it, one at a time, until it's retired with none left to run.
  private func serve() {
    while let work = next() {
      switch work {
      case .job(let job): job.runSynchronously(on: asUnownedTaskExecutor())
      case .plain(let body): body()
      }
    }
  }

  /// The next work to run, waiting for some: none once it's retired and has run it all.
  private func next() -> Work? {
    queue.withLock {
      while queued.isEmpty && !retired { queue.wait() }
      return queued.isEmpty ? nil : queued.removeFirst()
    }
  }

  /// Ends its thread once it has run what it was given.
  func retire() {
    queue.withLock {
      retired = true
      queue.signal()
    }
  }

  func enqueue(_ job: consuming ExecutorJob) {
    queued(.job(UnownedJob(job)))
  }

  /// Runs `body` on this thread itself, outside any task, once what it was given before has run.
  func run(_ body: @escaping @Sendable () -> Void) {
    queued(.plain(body))
  }

  /// Runs `work` once what it was given before has run.
  private func queued(_ work: Work) {
    queue.withLock {
      queued.append(work)
      queue.signal()
    }
  }

  /// Runs `job` on this thread, in a task that prefers it.
  func give(_ job: @escaping @Sendable () -> Void) {
    Task(executorPreference: self) { job() }
  }

  /// Runs `body` in a task that prefers this thread, which its structured children and the default
  /// actors it calls follow.
  func awaiting(_ body: @escaping @Sendable () async -> Void) {
    Task(executorPreference: self) { await body() }
  }
}

/// The threads no schedule is using.
final class Hands: Sendable {
  /// The pool every property's schedules take their threads from.
  static let shared = Hands()

  private let idle = Mutex<[Hand]>([])
  /// The most idle threads it keeps: those past it end, so a burst of checks at once leaves no
  /// crowd of threads behind, which on Darwin starve the system's own of threads to run on.
  let most: Int

  /// A pool that keeps at most `most` idle threads, twice the machine's cores unless said.
  init(most: Int = 2 * ProcessInfo.processInfo.activeProcessorCount) {
    self.most = most
  }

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
    let spare = idle.withLock { idle in
      idle += back
      let spare = idle.dropFirst(most)
      idle.removeLast(spare.count)
      return spare
    }
    for hand in spare { hand.retire() }
  }
}

/// How many seconds `duration` is.
func seconds(_ duration: Duration) -> TimeInterval {
  let (whole, fraction) = duration.components
  return TimeInterval(whole) + TimeInterval(fraction) / 1e18
}
