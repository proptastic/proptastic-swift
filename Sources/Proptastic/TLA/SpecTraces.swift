import Foundation
import ProptasticModels

/// One property's runs following a spec that has no graph, by TLC traces (decision 110). Each run's
/// steps are kept as it goes; once the runs are done, each distinct step goes to TLC, in one job,
/// at the constants the spec's config sets. If TLC doesn't allow one, the runs are run again, each
/// step judged as it's taken from what TLC said, so the first run that took it fails there and
/// shrinks as any failure does. A step a shrink reaches that TLC hasn't judged goes to TLC when its
/// run ends, with the run's other new steps. A state whose values are past TLC's 32-bit integers
/// left the model, as a state outside the constants does: counted, and the rest of that run isn't
/// checked.
///
/// TLC judges a step from the whole state, so the state must give every variable the spec
/// declares. It says nothing of behaviours no run reached, and checks the config's invariants only
/// on the state a failure reached.
final class SpecTraces<S> {
  let name: String
  let version: String
  let variables: (S) throws(NotTLA) -> TLAState
  let within: (S) -> Bool
  let spec: TracedSpec
  let actions: SpecActions
  let invariants: Invariants
  /// TLC, none when `PROPTASTIC_TLC` isn't set: then nothing is judged.
  let tlc: TLC?
  let steps = TracedSteps()
  /// The steps the run took, judging, that TLC hasn't judged yet: judged when the run ends.
  private var pending: [Taken] = []
  /// The TLC that judges each step as it's taken, as it does once TLC found one it doesn't allow;
  /// none till then.
  var judging: TLC?
  private(set) var runs = 0
  private(set) var left = 0
  /// Whether the run has left the model.
  private var out = false
  /// The state the run is at.
  private var at = 0

  /// A step a run took, and what its failure names: the steps up to it and the state it reached.
  struct Taken {
    let step: TracedSteps.Step
    let through: Left.Through
  }

  init(
    _ spec: Spec<S>, traced: TracedSpec, version: String, invariants: Invariants,
    unreachable: [Unreachable]
  ) {
    name = spec.name
    self.version = version
    variables = spec.variables
    within = spec.within
    self.spec = traced
    actions = SpecActions(
      spec: spec.name, version: version, actions: traced.followed.actions,
      unreachable: unreachable)
    self.invariants = invariants
    tlc = invariants.tlc
  }

  /// `spec Reserve sha256:1a2b3c4d`: the spec, and which version of it was followed.
  var named: String { "spec \(name) \(version)" }

  /// What watches the steps for it.
  var watching: Watching<S> {
    Watching(
      start: { state throws(Left) in try self.started(state) },
      step: { state, taken, drawn throws(Left) in try self.stepped(state, taken, drawn) },
      end: { () throws(Left) in try self.ended() })
  }

  /// A run starting from `state`: kept, unless it's outside the model.
  func started(_ state: S) throws(Left) {
    runs += 1
    pending.removeAll()
    let projected = try given(state)
    out = !within(state) || projected.values.contains(where: Self.beyond)
    guard !out else { return }
    at = steps.state(projected)
    let first = TracedSteps.Step.start(at)
    steps.took(first)
    if let judging {
      let through = Left.Through(taken: [], state: stateText(state))
      try judged(Taken(step: first, through: through), by: judging)
    }
  }

  /// The step `drawn`, the last of `taken`, which reached `state`: kept, unless the run left the
  /// model.
  func stepped(_ state: S, _ taken: [TakenStep], _ drawn: DrawnStep<S>) throws(Left) {
    guard !out, within(state) else { return leave() }
    let projected = try given(state)
    let last = SpecStep(drawn).last
    guard !projected.values.contains(where: Self.beyond), !Self.beyond(last) else {
      return leave()
    }
    let step = TracedSteps.Step(before: at, last: steps.last(last), after: steps.state(projected))
    steps.took(step)
    at = step.after
    if let judging {
      let through = Left.Through(taken: taken.map(\.said), state: stateText(state))
      try judged(Taken(step: step, through: through), by: judging)
    }
  }

  /// The run left the model: counted, and the rest of it isn't kept.
  private func leave() {
    out = true
    left += 1
  }

  /// The step `taken`, judged by `tlc`: fails at a step TLC didn't allow; one TLC hasn't judged
  /// waits for the run's end.
  private func judged(_ taken: Taken, by tlc: TLC) throws(Left) {
    switch steps.verdict(taken.step) {
    case nil: pending.append(taken)
    case .notAllowed:
      // A step before it TLC hasn't judged fails first, if it's one TLC doesn't allow.
      try ended()
      throw failed(taken, by: tlc)
    case .taken, .unchanged: break
    }
  }

  /// The run ended: the steps it took that TLC hasn't judged go to TLC, failing at the first it
  /// doesn't allow.
  func ended() throws(Left) {
    guard let tlc = judging, !pending.isEmpty else { return }
    let waiting = pending
    pending.removeAll()
    var distinct: [TracedSteps.Step] = []
    for taken in waiting where !distinct.contains(taken.step) { distinct.append(taken.step) }
    do throws(ModelFailure) {
      steps.judged(try TLCTraces(spec: spec).judged(by: tlc, steps, distinct))
    } catch {
      throw failing(error.description)
    }
    if let refused = waiting.first(where: { taken in steps.verdict(taken.step) == .notAllowed }) {
      throw failed(refused, by: tlc)
    }
  }

  /// The failure at a step TLC didn't allow, `taken`: a first state as the graph's is, a step as
  /// one, what the spec allowed, which `tlc` says, said once it's shown.
  private func failed(_ taken: Taken, by tlc: TLC) -> Left {
    let step = taken.step
    let before = steps.state(at: step.before)
    var left: Left
    if step.first {
      left = failing(
        "the state steps start from, \(TLA.plainly(before)), isn't one of spec \(name)'s initial "
          + "states")
    } else {
      let last = steps.last(at: step.last)
      let did = steps.state(at: step.after)
      let judge = TracedStep(spec: spec, invariants: invariants, tlc: tlc)
      left = failing(
        "does not follow \(named) (TLA+)\nstep \(taken.through.taken.count) is not one spec "
          + "\(name) allows: \(taken.through.taken.suffix(1).map(\.shown.flat).joined())",
        more: Later { judge.detail(before, last, did) })
    }
    left.through = taken.through
    return left
  }

  /// What the run fails with: `message`, keyed on the spec's name, saying `more` once shown.
  private func failing(_ message: String, more: Later = Later { "" }) -> Left {
    Left(message: message, key: "spec \(name)", more: more)
  }

  /// The state's variables, refused unless they're every variable the spec declares, and only
  /// those.
  private func given(_ state: S) throws(Left) -> TLAState {
    let projected: TLAState
    do throws(NotTLA) {
      projected = try variables(state)
    } catch {
      throw failing("proptastic: " + error.reason)
    }
    if let missing = spec.variables.first(where: { variable in projected[variable] == nil }) {
      throw refused("the state doesn't give its variable \(missing)")
    }
    if let extra = projected.keys.sorted().first(where: { key in !spec.variables.contains(key) }) {
      throw refused("\(extra) isn't one of its variables")
    }
    return projected
  }

  /// Why the state can't be judged.
  private func refused(_ why: String) -> Left {
    failing(
      "proptastic: spec \(name) has no graph, so TLC judges each step from the whole state, and "
        + why)
  }

  /// Whether a number in `value`, or a key of digits, is past TLC's 32-bit integers.
  static func beyond(_ value: TLA) -> Bool {
    switch value {
    case .number(let digits): Int32(digits) == nil
    case .seq(let items), .set(let items): items.contains(where: beyond)
    case .map(let entries):
      entries.contains { entry in
        (TLA.whole(entry.key) && Int32(entry.key) == nil) || beyond(entry.value)
      }
    case .text, .bool, .other: false
    }
  }
}

extension SpecTraces: Floor {
  var judgesLater: Bool { true }

  /// Every step the runs took goes to TLC, each distinct one once: whether it allowed them all. If
  /// not, from now on each step is judged as it's taken.
  func failedLater() throws(ModelFailure) -> Bool {
    guard let tlc else { return false }
    let unjudged = steps.unjudged
    if !unjudged.isEmpty {
      steps.judged(try TLCTraces(spec: spec).judged(by: tlc, steps, unjudged))
    }
    judging = steps.anyNotAllowed ? tlc : nil
    return judging != nil
  }

  /// `followed spec Reserve sha256:1a2b3c4d on 100 runs (TLC traces: 5,000 steps, 4,302 distinct)
  /// · actions Reserve 412 · … · left the model 0%`, the warnings, then how sure it is.
  func claim(random: Int, pointed: Pointed, explain: Bool) -> String {
    let taken = steps.byAction
    let share = SpecActions.share(left, of: taken.values.reduce(left, +))
    let unchecked =
      tlc == nil ? "\n! the steps weren't checked: set PROPTASTIC_TLC to TLC's tla2tools.jar" : ""
    return "followed \(named) on \(counted(runs, "run", "runs")) (TLC traces: "
      + "\(grouped(steps.steps)) steps, \(grouped(steps.distinct)) distinct) · actions "
      + actions.listed(taken) + " · left the model \(share)%"
      + HowSure.told(random, of: .runs, pointed: pointed, explain: explain)
      + SpecActions.warned(share) + unchecked
  }

  /// What the run fails with when an action never came up and isn't said to be unreachable, or
  /// came up though it's said to be, saying how to see it again.
  func floor(seed: Seed, rerun: String?) -> Unmet? {
    actions.floor(steps.byAction, runs: runs, seed: seed, rerun: rerun)
  }

  /// What a pass's event says of the spec and its actions.
  var said: [(String, JSON)] {
    actions.said(steps.byAction)
  }
}
