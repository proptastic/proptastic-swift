/// One schedule of steps that await, played on tasks (S13): each thread's steps are taken in a
/// task of their own, whose jobs, and those of its structured children and of the default actors
/// it calls, are enqueued on its lane, a task executor of its own; and one thread of proptastic's
/// own runs the lanes' jobs one at a time, the schedule picking the lane at each, so every
/// suspension is a point. A `Task { … }`, a detached task, the main actor and an actor with an
/// executor of its own run elsewhere, outside the schedule, as code outside the switch points
/// does on threads. As every thread's task runs on that one thread, `Thread.current` is the same
/// in all of them: what tells them apart is the task, never the thread.
final class Lanes: Sendable {
  let shared: Shared
  /// Each thread's lane, from 0.
  let lanes: [Lane]

  init(_ control: Control) {
    let shared = Shared(control)
    self.shared = shared
    lanes = control.done.indices.map { thread in Lane(thread, of: shared) }
  }

  /// Runs the lanes' jobs, one at a time, as the schedule picks them, until it's over.
  func drive() {
    while let next = shared.nextJob() {
      next.job.runSynchronously(on: lanes[next.lane].asUnownedTaskExecutor())
      shared.locked { control in control.running = nil }
    }
  }
}

extension Control {
  /// The lanes with a job to run: the last to run first.
  var ready: [Int] {
    let others = queues.indices.filter { thread in thread != last && !queues[thread].isEmpty }
    let going = last.flatMap { thread in queues[thread].isEmpty ? nil : thread }
    return (going.map { [$0] } ?? []) + others
  }

  /// The next job to run, of the lane the explorer picks from those with one, then running. A pick
  /// of another lane while the last could go on is a preemption, which the last's column says,
  /// `paused at an await`, unless it's between two of its steps.
  mutating func pickJob() -> Picked {
    let ready = self.ready
    guard !ready.isEmpty else { return .none }
    moves += 1
    let preempts = last.map(ready.contains) ?? false
    guard let pick = explorer.pick(ready.count, preempts: preempts) else { return .differently }
    if let last, preempts, pick > 0, !between.contains(last) {
      events.append(.detail(thread: last, text: pausedAtAwait))
    }
    (last, running) = (ready[pick], ready[pick])
    return .job(queues[ready[pick]].removeFirst(), lane: ready[pick])
  }

  /// No job was picked in `wait`: one running that doesn't return is its thread stuck, left
  /// running with the thread that runs the jobs; with none running, the tasks wait for what
  /// nothing scheduled gives, and are left waiting.
  mutating func stall(after wait: Duration) {
    let busy = running != nil
    end(.stuck(running.map { thread in blocked(thread, after: wait) } ?? unwoken(after: wait)))
    left = busy
  }
}

/// What a preempted task's column says where it suspended: its job ended at an `await`, ready to
/// go on, and another lane's ran.
let pausedAtAwait = "paused at an await"

/// What a schedule on tasks runs next.
enum Picked {
  /// A job, of the lane at `lane`.
  case job(UnownedJob, lane: Int)
  /// Nothing: no lane has a job.
  case none
  /// Nothing: the lanes with a job aren't as the same picks met before.
  case differently
}

/// A thread's lane: the task executor its steps' task prefers, whose jobs it gives the schedule.
final class Lane: TaskExecutor, @unchecked Sendable {
  let thread: Int
  /// The schedule, until it's gone: a job enqueued after is never run.
  private weak var shared: Shared?

  init(_ thread: Int, of shared: Shared) {
    self.thread = thread
    self.shared = shared
  }

  func enqueue(_ job: consuming ExecutorJob) {
    let job = UnownedJob(job)
    shared?.locked { control in control.queues[thread].append(job) }
  }
}

/// The task of the thread at `thread`, from 0, whose job didn't come back in `wait`, said so: on
/// tasks no lock is a point, so it says to wait by suspending, as a job that blocks blocks them all.
func blocked(_ thread: Int, after wait: Duration) -> String {
  """
  thread \(thread + 1)'s task didn't come back to proptastic in \(shownWait(wait)): a job of it \
  blocks the one thread every task runs on, waiting for something no task can give while it does \
  (a lock another task holds across an await, ProptasticSync's or any other; a semaphore; a \
  blocking sleep), or it never ends. On tasks, a lock isn't a point and every task shares one \
  thread: wait with await, never by blocking, and let a lock go before an await. It's left \
  running, with the thread the tasks run on, as Swift can't stop a thread
  """
}

/// The tasks of a schedule that waited for what nothing scheduled gave, for `wait`, said so.
func unwoken(after wait: Duration) -> String {
  """
  no thread's task went on in \(shownWait(wait)): each left awaits something proptastic doesn't \
  schedule (a Task { … }, a detached task, the main actor, an actor with an executor of its own, \
  a sleep, a continuation no task resumes), or nothing at all. They're left waiting
  """
}

/// A thread taking one schedule's steps on a task: the schedule, and which thread it is, from 0.
struct TaskWorker: Sendable {
  let shared: Shared
  let thread: Int

  /// Its steps, in order, a point before each but the first, as the task yields; then it's done.
  func takeAll(_ jobs: [AwaitedJob]) async {
    for (index, job) in jobs.enumerated() {
      if index > 0 {
        shared.locked { control in _ = control.between.insert(thread) }
        await Task.yield()
      }
      guard await take(index + 1, job) else { return }
    }
    shared.locked { control in control.done[thread] = true }
  }

  /// Its `number`th step, timed on the schedule's clock: whether the schedule goes on.
  private func take(_ number: Int, _ job: AwaitedJob) async -> Bool {
    let start = shared.locked { control in control.started(thread, number) }
    let took = await job.take()
    return shared.locked { control in
      control.ended(Call(thread: thread, number: number, start: start, end: 0, took: took))
    }
  }
}

/// One step ready to take on a task. Its state and closures aren't `Sendable`, but only one job
/// of the schedule runs at a time.
struct AwaitedJob: @unchecked Sendable {
  let take: () async -> Took
}
