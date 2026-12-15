/// The steps one property's runs took, each distinct step once: the state before it, the step as
/// the spec's `last` names it, and the state after (decision 110). Every spec variable is given, so
/// whether the spec allows a step depends on nothing else, and what TLC said of it is kept: a step
/// is judged once, however often the runs, or a shrink, take it.
final class TracedSteps {
  /// A step, by the ids of its states and its `last`, from 1; a run's first state is a step with no
  /// `last` and no state after, as TLC judges whether the spec starts there.
  struct Step: Hashable {
    let before: Int
    let last: Int
    let after: Int

    /// A run's first state, `state`.
    static func start(_ state: Int) -> Step {
      Step(before: state, last: 0, after: 0)
    }

    /// Whether it's a run's first state.
    var first: Bool { last == 0 }
  }

  /// What TLC said of a step.
  enum Verdict {
    /// The spec's step for it: what the step's action, with its arguments, reaches.
    case taken
    /// It changed nothing, where the spec has no such step.
    case unchanged
    /// Not one the spec allows; for a first state, not one it starts from.
    case notAllowed
  }

  private var stateIDs: [TLAState: Int] = [:]
  private var states: [TLAState] = []
  private var lastIDs: [TLA: Int] = [:]
  private var lasts: [TLA] = []
  /// The steps in the order they were first taken, each one's place in that order, and how often
  /// the runs took each.
  private var order: [Step] = []
  private var places: [Step: Int] = [:]
  private var times: [Int] = []
  private var verdicts: [Step: Verdict] = [:]

  /// The id of `state`, a spec variable to each value.
  func state(_ state: TLAState) -> Int {
    if let known = stateIDs[state] { return known }
    states.append(state)
    stateIDs[state] = states.count
    return states.count
  }

  /// The id of `last`, `<<"Reserve", "B">>`.
  func last(_ last: TLA) -> Int {
    if let known = lastIDs[last] { return known }
    lasts.append(last)
    lastIDs[last] = lasts.count
    return lasts.count
  }

  /// The state of id `id`.
  func state(at id: Int) -> TLAState {
    states[id - 1]
  }

  /// The `last` of id `id`.
  func last(at id: Int) -> TLA {
    lasts[id - 1]
  }

  /// A run took `step`, or started from it.
  func took(_ step: Step) {
    if let place = places[step] {
      times[place] += 1
    } else {
      places[step] = order.count
      order.append(step)
      times.append(1)
    }
  }

  /// What TLC said of `step`, if it has.
  func verdict(_ step: Step) -> Verdict? {
    verdicts[step]
  }

  /// The steps the runs took that TLC hasn't judged, in the order they were first taken.
  var unjudged: [Step] {
    order.filter { step in verdicts[step] == nil }
  }

  /// What TLC said of each of some steps.
  func judged(_ said: [Step: Verdict]) {
    for (step, verdict) in said { verdicts[step] = verdict }
  }

  /// Whether TLC said any step the runs took isn't allowed.
  var anyNotAllowed: Bool {
    verdicts.values.contains(.notAllowed)
  }

  /// How many steps the runs took, first states left out.
  var steps: Int {
    zip(order, times).reduce(0) { sum, taken in taken.0.first ? sum : sum + taken.1 }
  }

  /// How many distinct steps the runs took, first states left out.
  var distinct: Int {
    order.count(where: { step in !step.first })
  }

  /// How many steps the runs took of each action: those TLC said were the spec's step for them, or
  /// every step when TLC hasn't judged them.
  var byAction: [String: Int] {
    var out: [String: Int] = [:]
    for (step, times) in zip(order, times)
    where !step.first && [nil, .taken].contains(verdicts[step]) {
      out[Self.action(of: last(at: step.last)), default: 0] += times
    }
    return out
  }

  /// The action `last` names, `Reserve` of `<<"Reserve", "B">>`.
  static func action(of last: TLA) -> String {
    guard case .seq(let said) = last, case .text(let action) = said.first else { return "" }
    return action
  }
}
