/// The most steps taken one at a time while searching, before giving up.
let searchBudget = 200_000

/// What a search past its budget says.
let tooMany = "too many orders of the threads' steps to search: fewer threads or steps would do"

/// A search past its budget, as the try it was in fails.
struct Unsearchable: Error, CustomStringConvertible {
  var description: String { tooMany }
}

/// The furthest the search got: the order that fitted, as each step ended, then the step that
/// didn't fit after it and how it ended one at a time; no step when every one fitted but the state
/// ended otherwise. When the step ended as on its thread but broke an invariant, which.
struct Closest: Equatable {
  var fitted: [String]
  var call: Int?
  var got: String
  var invariant: Int?
}

/// One order tried one at a time, as far as it went: the steps that fitted, as they ended, then how
/// it stopped: the step that didn't fit and how it ended alone, `withdraw(1) → false`, or, `ended`,
/// the state that order left, unlike the threads'.
struct OrderTried: Equatable {
  var fitted: [String]
  var stopped: String
  var ended = false
}

/// Whether the steps one schedule's threads took could have happened one at a time (decision 39):
/// some order of them that keeps real time, a step that returned before another started coming
/// first, where, taken one at a time on a new state after the same first steps, every step ends as
/// it did on its thread, every invariant holds, and, where the state is `Equatable`, the state ends
/// equal to the one the threads left. The search is Wing and Gong's (1993), with Lowe's cache of
/// the steps done and the state they left (2017), keyed by the state's equality and hash (the
/// `stateEquality` binding, E10).
final class Linearizer<S> {
  let steps: Steps<S>
  let run: Threaded<S>
  /// The first steps the schedule took, which every order takes before its own.
  let first: [Int]
  let calls: [Call]
  /// The state the threads left.
  let shared: S
  /// Whether the steps are taken one at a time on a model, not on the code (decision 209): only
  /// how each step ended is compared then, not the state they left.
  let onModel: Bool
  /// How states are compared, where they are.
  let compared = Compared(S.self)
  /// The states searched from, each after the steps done, where states are compared.
  private var seen: Visited<UInt64, S>?
  /// How many steps it has taken one at a time.
  private(set) var taken = 0
  /// The most it takes, `searchBudget` but in its own tests.
  var budget = searchBudget
  private var closest: Closest?
  /// Whether the order that got furthest stopped at an invariant, its steps ending as they did.
  var brokeAnInvariant: Bool { closest?.invariant != nil }
  /// Every order the search tried and where it stopped, in the order it tried them, each once.
  private(set) var tried: [OrderTried] = []

  /// The search over the threads' `calls` in the schedule `result` of `run`.
  init(_ steps: Steps<S>, _ run: Threaded<S>, _ result: Scheduled<S>) {
    self.steps = steps
    self.run = run
    first = result.first
    calls = result.calls
    shared = result.state
    onModel = false
    seen = compared.map { compared in Visited(compared) }
  }

  /// The search over `calls`, the first steps' among them, of the schedule `result` of `run`, on
  /// the model `steps` start from.
  init(onModel steps: Steps<S>, _ run: Threaded<S>, _ result: Scheduled<S>, calls: [Call]) {
    self.steps = steps
    self.run = run
    first = []
    self.calls = calls
    shared = result.state
    onModel = true
    seen = compared.map { compared in Visited(compared) }
  }

  /// Nil if some order fits; else the closest the search came.
  func check() throws(Unsearchable) -> Closest? {
    var order: [Int] = []
    return try search(0, &order) ? nil : closest
  }

  /// Whether some order of the steps not `done`, after `order`, fits.
  private func search(_ done: UInt64, _ order: inout [Int]) throws(Unsearchable) -> Bool {
    guard order.count < calls.count else { return try endsTheSame(order) }
    for next in calls.indices where try placed(next, done, &order) {
      return true
    }
    return false
  }

  /// Whether some order with step `next` after `order`, and the rest after it, fits.
  private func placed(_ next: Int, _ done: UInt64, _ order: inout [Int]) throws(Unsearchable)
    -> Bool
  {
    guard done & (1 << next) == 0, mayGoNext(next, done), try fits(next, done | (1 << next), order)
    else {
      return false
    }
    order.append(next)
    defer { order.removeLast() }
    return try search(done | (1 << next), &order)
  }

  /// Whether no step still to place returned before step `next` started.
  private func mayGoNext(_ next: Int, _ done: UInt64) -> Bool {
    calls.indices.allSatisfy { other in
      done & (1 << other) != 0 || calls[other].end > calls[next].start
    }
  }

  /// Whether step `next`, after `order`, ends one at a time as it did on its thread, with every
  /// invariant holding, and leaves a state not already searched from with the steps `done`.
  private func fits(_ next: Int, _ done: UInt64, _ order: [Int]) throws(Unsearchable) -> Bool {
    let (state, pool) = try replayed(order)
    let took = take(calls[next], on: state, in: pool)
    var broken: Int?
    let got: String?
    if case .failed(let fault) = took {
      got = "failed: " + fault.message
    } else if took == calls[next].took {
      broken = steps.invariants.firstIndex { invariant in !invariant.holds(state) }
      got = broken.map { index in "broke invariant " + Escaping.quoted(steps.invariants[index].name)
      }
    } else {
      got = took.shown ?? ""
    }
    guard let got else { return seen?.insert(done, state) ?? true }
    note(order, call: next, got: got, invariant: broken)
    return false
  }

  /// Whether `order`, every step placed, leaves the state the threads left, where states are
  /// compared; a model's isn't.
  private func endsTheSame(_ order: [Int]) throws(Unsearchable) -> Bool {
    guard let compared, !onModel else { return true }
    let ended = try replayed(order).state
    guard !compared.equal(ended, shared) else { return true }
    note(order, call: nil, got: compared.text(ended), invariant: nil)
    return false
  }

  /// A new state with the first steps taken on it, then `order`'s, one at a time, and the
  /// handles they kept.
  private func replayed(_ order: [Int]) throws(Unsearchable) -> (state: S, pool: Pool) {
    let state = steps.start()
    let pool = Pool()
    for index in first { _ = steps.alone(run.first[index], on: state, in: pool) }
    for next in order {
      taken += 1
      guard taken <= budget else { throw Unsearchable() }
      _ = take(calls[next], on: state, in: pool)
    }
    return (state, pool)
  }

  /// Takes `call`'s step on `state`, one at a time, its handles from `pool`.
  private func take(_ call: Call, on state: S, in pool: Pool) -> Took {
    steps.alone(run.step(call), on: state, in: pool)
  }

  /// The order searched as far as `order`, stopped at the step `call`, which got `got`, or with
  /// every step placed, the state ending as `got`.
  private func note(_ order: [Int], call: Int?, got: String, invariant: Int?) {
    let fitted = order.map(said)
    let text = call.map { call in "\(shown(call)) → \(got)" } ?? got
    let stopped = OrderTried(fitted: fitted, stopped: text, ended: call == nil)
    if !tried.contains(stopped) { tried.append(stopped) }
    if order.count > closest?.fitted.count ?? -1 {
      closest = Closest(fitted: fitted, call: call, got: got, invariant: invariant)
    }
  }

  /// `withdraw(60) → true`: the step at `index` as it ended on its thread.
  func said(_ index: Int) -> String {
    calls[index].took.shown.map { took in "\(shown(index)) → \(took)" } ?? shown(index)
  }

  /// `withdraw(60)`: the step at `index`.
  func shown(_ index: Int) -> String {
    run.step(calls[index]).said.shown.flat
  }

  /// The state the threads left, as a failure shows it where states are compared.
  var left: String? {
    compared?.text(shared)
  }
}
