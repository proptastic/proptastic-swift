/// One step as a thread took it: which thread, which of its steps, from 1, when it started and
/// returned on the schedule's clock, and how it went.
struct Call: Equatable, Sendable {
  let thread: Int
  let number: Int
  let start: Int
  let end: Int
  let took: Took

  /// The `thread` of a step taken before the threads.
  static let first = -1
}

/// How a schedule ended before every thread was done.
enum Ended: Equatable, Sendable {
  /// No thread could go on, and some weren't done: what each waits for.
  case deadlock(String)
  /// A thread didn't come back to a point: what the failure says of it.
  case stuck(String)
  /// proptastic's own: the steps ran differently on the same schedule.
  case error(String)
  /// A thread's step failed: which thread, which of its steps, from 1, and how.
  case failed(thread: Int, number: Int, fault: Fault)
  /// The first step taken `number`th failed.
  case firstFailed(number: Int, fault: Fault)
  /// The invariant at `invariant` broke after the `number`th first step taken.
  case firstBroke(number: Int, invariant: Int)
}

/// One schedule's state: which thread runs, which are done or waiting for a lock, what they did,
/// and how it ended. Only the thread holding the schedule's lock reads or changes it, and a point
/// is a pick of which thread goes on, so the same picks are the same run, every time (decision
/// 39).
///
/// Swift can't unwind a thread, so one in the middle of a step when the schedule ends another way
/// can't be stopped there. Each such thread finishes its step instead, one at a time, its turn
/// coming round at each point, every lock it asks for given at once, as it's no longer judged;
/// then the schedule's threads go back for the next. Only once a thread is stuck, running where
/// proptastic can't take turns with it, are the others left waiting, with it, for good.
struct Control: Sendable {
  /// The thread whose turn it is: once the schedule is over, to finish its step.
  var running: Int?
  var done: [Bool]
  /// The lock each thread waits for, if any.
  var waits: [(serial: UInt64, name: String)?]
  /// Which threads are in the middle of a step.
  var inStep: [Bool]
  var locks = Locks()
  /// On tasks, each thread's lane's jobs, waiting to run, and the lane whose job ran last.
  var queues: [[UnownedJob]]
  var last: Int?
  /// On tasks, the lanes between two of their steps, each until it starts the next: a preemption
  /// there says nothing, as a yield between steps may take more than one job.
  var between: Set<Int> = []
  var events: [Move] = []
  var calls: [Call] = []
  /// When each step started and returned, in the order things happened.
  var clock = 0
  /// Every pick made, so a thread that reaches no point for long is seen to be stuck.
  var moves = 0
  /// What the running thread does next, which a preemption at its point names: none before a
  /// step.
  var pausedAt = ""
  var over = false
  /// Whether the threads still in a step are left waiting for good, as one is stuck.
  var left = false
  var ended: Ended?
  var explorer: Explorer

  /// A schedule of `threads` threads, none begun, picked by `explorer`.
  init(threads: Int, explorer: Explorer) {
    done = Array(repeating: false, count: threads)
    waits = Array(repeating: nil, count: threads)
    inStep = done
    queues = Array(repeating: [], count: threads)
    self.explorer = explorer
  }

  /// Picks the thread to go on, `from` the running one when it could go on too: a preemption if
  /// it's another. With no thread to go on, the schedule is over: a deadlock if some aren't done.
  mutating func decide(from: Int?) {
    moves += 1
    let options = self.options(from)
    guard !options.isEmpty else { return end(done.allSatisfy { $0 } ? nil : .deadlock(deadlock)) }
    guard let pick = explorer.pick(options.count, preempts: from != nil) else {
      return end(.error(differently))
    }
    run(options[pick], from: from)
  }

  /// The threads that could go on, neither done nor waiting for a lock: `from` first, when it's
  /// running and could.
  func options(_ from: Int?) -> [Int] {
    let others = done.indices.filter { thread in
      thread != from && !done[thread] && waits[thread] == nil
    }
    return (from.map { [$0] } ?? []) + others
  }

  /// `deadlock: thread 1 holds "London", waits for "NewYork"; thread 2 holds "NewYork", waits for
  /// "London"`.
  var deadlock: String {
    let waiting = waits.indices.compactMap { thread in
      waits[thread].map { lock in
        "thread \(thread + 1) holds \(locks.held(by: thread)), waits for \(lock.name)"
      }
    }
    return "deadlock: " + waiting.joined(separator: "; ")
  }

  /// `next` goes on, saying where `from`, the thread that was running, paused, if it could have
  /// gone on.
  mutating func run(_ next: Int, from: Int?) {
    running = next
    let paused = pausedAt
    pausedAt = ""
    if let from, from != next, !paused.isEmpty {
      events.append(.detail(thread: from, text: "paused before it " + paused))
    }
  }

  /// The clock's time now, which then moves on.
  mutating func tick() -> Int {
    defer { clock += 1 }
    return clock
  }

  /// The threads left for good: the stuck one, and those in a step, waiting for good with it.
  var leftBehind: Set<Int> {
    guard left else { return [] }
    let waiting = inStep.indices.filter { thread in inStep[thread] }
    return Set(waiting + (running.map { [$0] } ?? []))
  }

  /// Whether the schedule is over and its threads are out of their steps, or left.
  var finished: Bool {
    over && (left || !inStep.contains(true))
  }

  /// The schedule is over, `why` if not every thread finished; said once. The threads in a step
  /// finish it one at a time, the first after the running one first, unless one is stuck.
  mutating func end(_ why: Ended?) {
    guard !over else { return }
    ended = why
    over = true
    if case .stuck? = why {
      left = true
    } else {
      handOn(after: running)
    }
  }

  /// Once the schedule is over, the turn goes to the next thread still in a step after `thread`,
  /// round to `thread` itself: none when no thread is.
  mutating func handOn(after thread: Int?) {
    moves += 1
    let count = inStep.count
    let start = (thread ?? count - 1) + 1
    running = (start..<(start + count)).lazy.map { place in place % count }.first { next in
      inStep[next]
    }
  }
}

/// How long a schedule has gone with no thread reaching a point, in tenths of the wait for one.
/// Only a tenth that timed out counts, as a condition may wake with no signal.
struct Quiet: Equatable {
  private var moves: Int
  private var tenths = 0

  /// Quiet since the schedule had made `moves` picks.
  init(since moves: Int) {
    self.moves = moves
  }

  /// Whether, now `moves` picks are made, after a tenth that `timedOut` or was woken, the whole
  /// wait has gone with no point reached.
  mutating func forTheWholeWait(_ moves: Int, timedOut: Bool) -> Bool {
    if moves > self.moves {
      self = Quiet(since: moves)
    } else if timedOut {
      tenths += 1
    }
    return tenths == 10
  }
}

/// The thread at `thread`, from 0, which didn't come back to a point in `wait`, said so.
func stuck(_ thread: Int, after wait: Duration) -> String {
  """
  thread \(thread + 1) didn't come back to proptastic in \(shownWait(wait)): it's waiting on \
  something proptastic doesn't schedule (a lock not from ProptasticSync, a semaphore, a sleep, \
  another thread), or it never ends. Take its locks from ProptasticSync. It's left running, \
  holding the state, as Swift can't stop a thread
  """
}

/// `10 seconds`, or `300 ms` short of a whole second.
func shownWait(_ wait: Duration) -> String {
  let (whole, fraction) = wait.components
  guard fraction == 0 else { return "\(whole * 1000 + fraction / 1_000_000_000_000_000) ms" }
  return "\(whole) seconds"
}
