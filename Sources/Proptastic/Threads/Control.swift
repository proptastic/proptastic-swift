/// One step as a thread took it: which thread, which of its steps, from 1, when it started and
/// returned on the schedule's clock, and how it went.
struct Call: Equatable, Sendable {
  let thread: Int
  let number: Int
  let start: Int
  let end: Int
  let took: Took
}

/// How a schedule ended before every thread was done.
enum Ended: Equatable, Sendable {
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

/// One schedule's state: which thread runs, which are done, what they did, and how it ended. Only
/// the thread holding the schedule's lock reads or changes it, and a point is a pick of which
/// thread goes on, so the same picks are the same run, every time (decision 39).
struct Control: Sendable {
  /// The thread whose turn it is.
  var running: Int?
  var done: [Bool]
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
  var ended: Ended?
  var explorer: Explorer

  /// A schedule of `threads` threads, none begun, picked by `explorer`.
  init(threads: Int, explorer: Explorer) {
    done = Array(repeating: false, count: threads)
    self.explorer = explorer
  }

  /// Picks the thread to go on, `from` the running one when it could go on too: a preemption if
  /// it's another. With no thread to go on, the schedule is over.
  mutating func decide(from: Int?) {
    moves += 1
    let options = self.options(from)
    guard !options.isEmpty else { return end(nil) }
    guard let pick = explorer.pick(options.count, preempts: from != nil) else {
      return end(.error(differently))
    }
    run(options[pick], from: from)
  }

  /// The threads that could go on: `from` first, when it's running and could.
  func options(_ from: Int?) -> [Int] {
    let others = done.indices.filter { thread in thread != from && !done[thread] }
    return (from.map { [$0] } ?? []) + others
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

  /// The thread left stuck, when the schedule ended with one.
  var stuck: Int? {
    guard case .stuck? = ended else { return nil }
    return running
  }

  /// The schedule is over, `why` if not every thread finished; said once.
  mutating func end(_ why: Ended?) {
    guard !over else { return }
    ended = why
    over = true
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
    if moves != self.moves {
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
  something proptastic doesn't schedule (a lock, a semaphore, a sleep, another thread), or it \
  never ends. It's left running, holding the state, as Swift can't stop a thread
  """
}

/// `10 seconds`, or `300 ms` short of a whole second.
func shownWait(_ wait: Duration) -> String {
  let (whole, fraction) = wait.components
  guard fraction == 0 else { return "\(whole * 1000 + fraction / 1_000_000_000_000_000) ms" }
  return "\(whole) seconds"
}
