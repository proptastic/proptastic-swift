import Foundation
@_spi(Points) import ProptasticSync

/// How long a thread of steps may go without reaching a point before it's stuck: 10 seconds
/// (decision 39), or shorter in proptastic's own tests of a stuck one.
enum Stuck {
  @TaskLocal static var after: Duration = .seconds(10)
}

/// One schedule as its threads share it: its `Control`, under the lock of the condition each
/// thread waits on for its turn. The threads pass a baton: only the one whose turn it is runs, the
/// others waiting at a point proptastic sees.
final class Shared: @unchecked Sendable {
  private let turn = NSCondition()
  private var control: Control

  init(_ control: Control) {
    self.control = control
  }

  /// Runs `body` under the schedule's lock, waking every thread waiting on it after.
  private func held<T>(_ body: () -> T) -> T {
    turn.lock()
    defer {
      turn.broadcast()
      turn.unlock()
    }
    return body()
  }

  /// Changes or reads the schedule under its lock, waking every thread waiting on it after.
  @discardableResult
  func locked<T>(_ body: (inout Control) -> T) -> T {
    held { body(&control) }
  }

  /// Picks the thread to go on, `from` the running one, then waits until it's `me`'s turn: whether
  /// it is, as it isn't once the schedule is over.
  func decide(me: Int, from: Int?) -> Bool {
    locked { control in control.decide(from: from) }
    return turned(me)
  }

  /// Waits until it's `me`'s turn: whether it is, as it isn't once the schedule is over.
  func turned(_ me: Int) -> Bool {
    held {
      while control.running != me && !control.over { turn.wait() }
      return !control.over
    }
  }

  /// Waits, in the middle of `me`'s step, until it's its turn: whether the schedule is still on.
  /// Once it's over, the turn comes round to finish the step, unless the threads are left, when it
  /// waits for good, as Swift can't unwind a thread.
  func within(_ me: Int) -> Bool {
    held {
      while control.running != me || control.left { turn.wait() }
      return !control.over
    }
  }

  /// Waits for the schedule to end and its threads to finish their steps, in tenths of `wait`: ten
  /// in a row with no thread reaching a point is a thread stuck, which `leave` says, waking the
  /// threads that wait for their turn. On threads, that ends the schedule, or, once it's over,
  /// leaves the threads still in a step.
  func awaited(
    _ wait: Duration,
    leaving leave: (inout Control, Duration) -> Void = { control, wait in control.leave(after: wait)
    }
  ) {
    held {
      var quiet = Quiet(since: control.moves)
      while !control.finished {
        let woken = turn.wait(until: Date().addingTimeInterval(seconds(wait) / 10))
        if quiet.forTheWholeWait(control.moves, timedOut: !woken) { leave(&control, wait) }
      }
    }
  }

  /// The next job of a schedule on tasks, of the lane it picks, waiting while no lane has one:
  /// none once the schedule is over, as it is when no lane has one and every thread is done.
  func nextJob() -> (job: UnownedJob, lane: Int)? {
    held {
      while !control.over {
        switch control.pickJob() {
        case .job(let job, let lane): return (job, lane)
        case .differently: control.end(.error(differently))
        case .none where control.done.allSatisfy({ $0 }): control.end(nil)
        case .none: turn.wait()
        }
      }
      return nil
    }
  }
}

extension Control {
  /// The step `call` says ended, as it went, the clock's time now its end: whether the schedule
  /// goes on, as it doesn't after the step's own failure, nor once it's over, when the turn goes to
  /// the next thread still in a step.
  mutating func ended(_ call: Call) -> Bool {
    guard !over else {
      handOn(after: call.thread)
      return false
    }
    if case .failed(let fault) = call.took {
      end(.failed(thread: call.thread, number: call.number, fault: fault))
      return false
    }
    if let text = call.took.shown { events.append(.ended(thread: call.thread, text: text)) }
    calls.append(
      Call(
        thread: call.thread, number: call.number, start: call.start, end: tick(), took: call.took))
    return true
  }

  /// `thread` starts its `number`th step: the clock's time now.
  mutating func started(_ thread: Int, _ number: Int) -> Int {
    if between == thread { between = nil }
    events.append(.started(thread: thread, number: number))
    return tick()
  }

  /// No thread came back to a point in `wait`: the running one is stuck, which ends the schedule
  /// unless it was over, and the threads still in a step are left.
  mutating func leave(after wait: Duration) {
    if let running { end(.stuck(stuck(running, after: wait))) }
    left = true
  }
}

/// A thread taking one schedule's steps: the schedule, which thread it is, from 0, and the thread
/// of proptastic's own it runs on. It's the points `ProptasticSync`'s types call on that thread.
struct Worker: Points {
  let shared: Shared
  let thread: Int
  let hand: Hand

  /// Its steps, in order, a point before each but the first, once it's its turn; then it's done.
  /// It stops at a point once the schedule is over.
  func takeAll(_ jobs: [Job]) {
    guard shared.turned(thread) else { return }
    for (index, job) in jobs.enumerated() {
      guard index == 0 || point(), take(index + 1, job) else { return }
    }
    shared.locked { control in
      control.done[thread] = true
      control.decide(from: nil)
    }
  }

  /// Its `number`th step, timed on the schedule's clock: whether the schedule goes on, as it
  /// doesn't after the step's own failure.
  private func take(_ number: Int, _ job: Job) -> Bool {
    let start = shared.locked { control in
      control.inStep[thread] = true
      return control.started(thread, number)
    }
    let took = job.take()
    return shared.locked { control in
      control.inStep[thread] = false
      return control.ended(Call(thread: thread, number: number, start: start, end: 0, took: took))
    }
  }

  /// A point, before a step: the schedule says which thread goes on, perhaps this one. Whether
  /// this one goes on, as none does once the schedule is over.
  func point() -> Bool {
    shared.decide(me: thread, from: thread)
  }

  var here: Bool { Thread.current === hand.thread }

  func point(_ at: String) {
    shared.locked { control in
      guard !control.over else { return control.handOn(after: thread) }
      control.pausedAt = at
      control.decide(from: thread)
    }
    _ = shared.within(thread)
  }

  func lock(_ lock: LockName) -> Taken {
    point(shared.locked { control in control.taking(lock) })
    return taken(lock)
  }

  /// `lock`, once it's free, waiting while it isn't: `held`, or `over` once the schedule is.
  private func taken(_ lock: LockName) -> Taken {
    if let taken = shared.locked({ control in control.take(lock, by: thread) }) { return taken }
    _ = shared.within(thread)
    return taken(lock)
  }

  func tryLock(_ lock: LockName) -> Taken {
    point(shared.locked { control in control.trying(lock) })
    return shared.locked { control in control.tryTake(lock, by: thread) }
  }

  func unlock(_ lock: LockName) -> Bool {
    shared.locked { control in control.letGo(lock, by: thread) }
  }
}

/// One step ready to take on a thread. Its state and closures aren't `Sendable`, but only the
/// thread whose turn it is runs, each turn handed over under the schedule's lock, so no two threads
/// touch them at once.
struct Job: @unchecked Sendable {
  let take: () -> Took
}
