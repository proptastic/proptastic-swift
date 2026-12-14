import Foundation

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

  /// Waits for the schedule to end, in tenths of `wait`: ten in a row with no thread reaching a
  /// point is a thread stuck, which ends it, waking the threads that wait for their turn.
  func awaited(_ wait: Duration) {
    held {
      var quiet = Quiet(since: control.moves)
      while !control.over {
        let woken = turn.wait(until: Date().addingTimeInterval(seconds(wait) / 10))
        if quiet.forTheWholeWait(control.moves, timedOut: !woken), let running = control.running {
          control.end(.stuck(stuck(running, after: wait)))
        }
      }
    }
  }
}

/// A thread taking one schedule's steps: the schedule, and which thread it is, from 0.
struct Worker: Sendable {
  let shared: Shared
  let thread: Int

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
      control.events.append(.started(thread: thread, number: number))
      return control.tick()
    }
    let took = job.take()
    return shared.locked { control in
      if case .failed(let fault) = took {
        control.end(.failed(thread: thread, number: number, fault: fault))
        return false
      }
      if let text = took.shown { control.events.append(.ended(thread: thread, text: text)) }
      let call = Call(thread: thread, number: number, start: start, end: control.tick(), took: took)
      control.calls.append(call)
      return true
    }
  }

  /// A point, before a step: the schedule says which thread goes on, perhaps this one. Whether
  /// this one goes on, as none does once the schedule is over.
  func point() -> Bool {
    shared.decide(me: thread, from: thread)
  }
}

/// One step ready to take on a thread. Its state and closures aren't `Sendable`, but only the
/// thread whose turn it is runs, each turn handed over under the schedule's lock, so no two threads
/// touch them at once.
struct Job: @unchecked Sendable {
  let take: () -> Took
}
