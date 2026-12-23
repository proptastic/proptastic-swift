/// The most preemptions a schedule makes.
let mostPreemptions = 2

/// The most schedules a try runs.
let mostSchedules = 1000

extension Steps where S: AnyObject & Sendable {
  /// Plays `run` on every schedule within the bound, fewest preemptions first, up to 1,000,
  /// throwing the failure of the first that goes wrong: the check of a property on threads. How
  /// many schedules it played; what it searched goes to `searched`. Each bound's search runs every
  /// schedule within it, the fewer preemptions' among them, so a run that reaches the cap partway
  /// through a bound has searched in full only the bound before it. Each schedule's answers must
  /// be `model`'s too, these steps on the state it gives, where there's one (decision 209).
  @discardableResult
  func play(_ run: Threaded<S>, into searched: Searched? = nil, following model: Steps<S>? = nil)
    throws -> Int
  {
    var schedules = 0
    var full = Bound(bound: nil, schedules: 0)
    for bound in 0...mostPreemptions {
      var explorer = Explorer(bound: bound)
      var within = 0
      repeat {
        guard schedules < mostSchedules else {
          searched?.add(full.bound == nil ? Bound(bound: nil, schedules: within) : full)
          return schedules
        }
        schedules += 1
        within += 1
        let (result, back) = awaits ? scheduledOnTasks(run, explorer) : scheduled(run, explorer)
        try judged(result, of: run)
        if let model { try follows(model, result, of: run) }
        explorer = back
      } while explorer.next()
      full = Bound(bound: bound, schedules: within)
    }
    searched?.add(full)
    return schedules
  }

  /// Fails, with the interleaving, when the schedule `result` of `run` ended before every thread
  /// was done, left the state breaking an invariant, or gave answers no order of its steps, one
  /// at a time, gives.
  func judged(_ result: Scheduled<S>, of run: Threaded<S>) throws {
    if let ended = result.ended {
      throw failed(ended, of: run, first: result.first).traced(run, result)
    }
    if let broken = invariants.first(where: { invariant in !invariant.holds(result.state) }) {
      let message = "invariant \(Escaping.quoted(broken.name)) broke after the threads' steps"
      throw Failing(message, key: "invariant " + broken.name).traced(run, result)
    }
    if let failing = try noOrder(Linearizer(self, run, result)) {
      throw failing.traced(run, result)
    }
  }

  /// Fails, with the interleaving, when no order of the steps, one at a time on `model`, the first
  /// ones first, ends each as it ended on the code. The threads' answers fit an order on the code
  /// by now, so where none on the model does, that order is where the two differ, on one thread.
  func follows(_ model: Steps<S>, _ result: Scheduled<S>, of run: Threaded<S>) throws {
    let calls = withFirst(result, of: run)
    let linearizer = Linearizer(onModel: model, run, result, calls: calls)
    if var failing = try noOrder(linearizer) {
      failing.key = "not the model's"
      throw failing.traced(run, result)
    }
  }

  /// The calls of `result`, a schedule of `run`, after the steps it took before the threads, as
  /// calls that ended before any thread's began: taken again on a new state for how each ended.
  private func withFirst(_ result: Scheduled<S>, of run: Threaded<S>) -> [Call] {
    let (state, pool) = (start(), Pool())
    let first = result.first.enumerated().map { place, index in
      let start = 2 * (place - result.first.count)
      let took = alone(run.first[index], on: state, in: pool)
      return Call(thread: Call.first, number: index + 1, start: start, end: start + 1, took: took)
    }
    return first + result.calls
  }

  /// When no order of the steps, one at a time, gives what the threads saw, why, keyed on the
  /// invariant when a step that ended as on its thread broke it one at a time, so shrinking may
  /// take away the steps after it that hid it from the end state.
  func noOrder(_ linearizer: Linearizer<S>) throws(Unsearchable) -> Failing? {
    guard let closest = try linearizer.check() else { return nil }
    let key = closest.invariant.map { index in "invariant " + invariants[index].name }
    let said = Proptastic.noOrder(linearizer, focus: closest.call, width: widthByDefault)
    return Failing(said, key: key ?? "no order")
  }

  /// What a schedule of `run` that ended early, having taken the steps `first` says first, fails
  /// with.
  func failed(_ ended: Ended, of run: Threaded<S>, first: [Int]) -> Failing {
    switch ended {
    case .deadlock(let message): return Failing(message, key: "deadlock")
    case .stuck(let message): return Failing(message, key: "stuck")
    case .error(let message): return Failing(message, key: "error")
    case .failed(let thread, let number, let fault):
      let step = run.threads[thread][number - 1].said.shown.flat
      return Failing(fault: fault, line: "step \(number) of thread \(thread + 1) failed: \(step)")
    case .firstFailed(let number, let fault):
      let step = run.first[first[number - 1]].said.shown.flat
      return Failing(fault: fault, line: "step \(number) of the first steps failed: \(step)")
    case .firstBroke(let number, let index):
      let name = invariants[index].name
      let message =
        "invariant \(Escaping.quoted(name)) broke after step \(number) of the first steps"
      return Failing(message, key: "invariant " + name)
    }
  }
}

/// How a schedule fails: its failure, the line naming the step whose own failure it was, and
/// what keys the bug when it isn't the step's.
struct Failing: Equatable {
  var fault: Fault
  var line: String?
  var key: String?

  /// A failure of proptastic's own judging, saying `message`, keyed on `key`.
  init(_ message: String, key: String) {
    fault = Fault(message: message, kind: .issue(at: nil))
    self.key = key
  }

  /// A step's own failure, `fault`, named by `line`.
  init(fault: Fault, line: String) {
    self.fault = fault
    self.line = line
  }

  /// It, with the interleaving of `result`, the schedule of `run` that did it, as a run of steps
  /// throws it.
  func traced<S>(_ run: Threaded<S>, _ result: Scheduled<S>) -> Traced {
    var fault = fault
    fault.trace = Trace(
      taken: [], state: nil, ending: .failed,
      threads: interleaving(run, result, line: line, key: key))
    return Traced(fault: fault)
  }
}

/// What `result`, a schedule of `run`, did, as a failure shows it, leading with `line` under its
/// message and keyed on `key`.
func interleaving<S>(_ run: Threaded<S>, _ result: Scheduled<S>, line: String?, key: String?)
  -> Interleaving
{
  Interleaving(
    events: result.events, first: result.first.map { index in run.first[index].said },
    threads: run.threads.map { steps in steps.map(\.said) }, line: line, key: key)
}
