// SS4 spike: async steps run on a task executor of proptastic's own, which runs one job at a time
// in an order the schedule chooses. Not proptastic's design: just enough to see what it reaches.
import Foundation

/// Runs every job enqueued on it, one at a time, on the thread that calls `drive`, choosing the
/// next from those ready by the schedule's choices.
public final class Controlled: TaskExecutor, @unchecked Sendable {
  private let lock = NSLock()
  private var ready: [UnownedJob] = []
  private var wakeups = 0
  private let signal = NSCondition()

  public init() {}

  public func enqueue(_ job: consuming ExecutorJob) {
    let unowned = UnownedJob(job)
    lock.withLock { ready.append(unowned) }
    signal.lock(); wakeups += 1; signal.signal(); signal.unlock()
  }

  /// Runs jobs until `finished()` says the steps are done. `choose(n)` picks one of `n` ready
  /// jobs. Returns how many choices had more than one job ready, and whether it stalled: no job
  /// ready, the steps unfinished, for longer than `patience`.
  public func drive(
    choose: (Int) -> Int, finished: () -> Bool, patience: TimeInterval = 0.2
  ) -> (points: Int, stalled: Bool) {
    var points = 0
    driverThread.withLock { $0 = pthread_self() }
    while !finished() {
      let job: UnownedJob? = lock.withLock {
        guard !ready.isEmpty else { return nil }
        let index = ready.count > 1 ? choose(ready.count) : 0
        if ready.count > 1 { points += 1 }
        return ready.remove(at: index)
      }
      if let job {
        job.runSynchronously(on: asUnownedTaskExecutor())
        continue
      }
      signal.lock()
      let seen = wakeups
      let woke = signal.wait(until: Date().addingTimeInterval(patience)) || wakeups != seen
      signal.unlock()
      if !woke && !finished() && lock.withLock({ ready.isEmpty }) { return (points, true) }
    }
    return (points, false)
  }
}

/// Starts each step as a task preferring the executor, drives them all on a thread of its own,
/// and returns what `result` says afterwards.
public func runSteps<Result: Sendable>(
  _ steps: [@Sendable () async -> Void], choices: [Int], result: @Sendable @escaping () -> Result
) async -> (Result, points: Int, stalled: Bool) {
  let executor = Controlled()
  let done = Done()
  for step in steps {
    Task(executorPreference: executor) {
      await step()
      done.lock.withLock { done.count += 1 }
    }
  }
  let picks = Choices(choices)
  return await withCheckedContinuation { continuation in
    let driver = Thread {
      let outcome = executor.drive(
        choose: { count in
          defer { picks.next += 1 }
          return picks.next < picks.list.count ? picks.list[picks.next] % count : 0
        },
        finished: { done.lock.withLock { done.count == steps.count } })
      continuation.resume(returning: (result(), outcome.points, outcome.stalled))
    }
    driver.name = "proptastic-driver"
    driver.start()
  }
}

final class Done: @unchecked Sendable { var count = 0; let lock = NSLock() }
final class Choices: @unchecked Sendable { var list: [Int]; var next = 0; init(_ list: [Int]) { self.list = list } }

/// The thread `drive` runs jobs on, so a test can ask whether it's running there.
let driverThread = LockedThread()
public final class LockedThread: @unchecked Sendable {
  private let lock = NSLock()
  private var thread: pthread_t?
  func withLock(_ body: (inout pthread_t?) -> Void) { lock.withLock { body(&thread) } }
}
public func onTheExecutor() -> Bool {
  var here = false
  driverThread.withLock { if let thread = $0 { here = pthread_equal(thread, pthread_self()) != 0 } }
  return here
}
