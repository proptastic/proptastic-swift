/// What checks each step a stateful test's run takes, as a spec it follows does (decision 34):
/// told when a run starts, and of each step it takes.
struct Watching<S> {
  /// Whether a run may start from the state, or what it fails with.
  let start: (S) throws(Left) -> Void
  /// Whether the last of the steps taken, the step drawn, which reached the state, is one the spec
  /// allows, or what the run fails with.
  let step: (S, [TakenStep], DrawnStep<S>) throws(Left) -> Void
  /// Whether the run, ended with no step failing, followed the spec, where its steps are judged
  /// once it ends; or what it fails with.
  var end: () throws(Left) -> Void = {}
}

/// What a run that left the spec it follows fails with: its message, what keys the bug, and what it
/// says once it's shown; and, for a step judged after the run went on, the steps up to it and the
/// state it reached.
struct Left: Error {
  let message: String
  let key: String
  let more: Later
  var through: Through?

  /// The steps a run took up to the step that left the spec, and the state's text after it.
  struct Through {
    let taken: [Said]
    let state: String?
  }
}

/// One property's runs following a spec: the spec, and what they reached of it.
final class SpecFollowing<S> {
  let name: String
  let version: String
  let graph: Graph
  /// The invariants its config names, which a failure says the code's state keeps or breaks.
  let invariants: Invariants
  let variables: (S) throws(NotTLA) -> TLAState
  let within: (S) -> Bool
  let unreachable: [Unreachable]
  /// Each action's steps taken.
  private(set) var taken: [String: Int] = [:]
  /// The edges the steps took.
  private(set) var reached: Set<Edge> = []
  private(set) var runs = 0
  /// The steps that changed the state within the model, and those that left it.
  private(set) var changed = 0
  private(set) var left = 0
  /// The spec's states the run is at.
  private var at: [String] = []
  /// Whether the run has left the model.
  private var out = false

  /// An edge the steps took, from one of the spec's states to another.
  struct Edge: Hashable {
    let from: String
    let to: String
  }

  init(
    _ spec: Spec<S>, graph: Graph, version: String, invariants: Invariants,
    unreachable: [Unreachable]
  ) {
    name = spec.name
    self.version = version
    self.graph = graph
    self.invariants = invariants
    variables = spec.variables
    within = spec.within
    self.unreachable = unreachable
  }

  /// `spec Reserve sha256:1a2b3c4d`: the spec, and which version of it was followed.
  var named: String { "spec \(name) \(version)" }

  /// What watches the steps for it.
  var watching: Watching<S> {
    Watching(
      start: { state throws(Left) in try self.started(state) },
      step: { state, taken, drawn throws(Left) in try self.stepped(state, taken, drawn) })
  }

  /// A run starting from `state`: it must be one of the spec's initial states, unless it's outside
  /// the model.
  func started(_ state: S) throws(Left) {
    runs += 1
    out = !within(state)
    guard !out else { return }
    let projected = try self.projected(state)
    at = matching(graph.initial, projected, step: nil)
    guard at.isEmpty else { return }
    throw failing(
      "the state steps start from, \(TLA.plainly(projected)), isn't "
        + "one of spec \(name)'s initial states")
  }

  /// The step `drawn`, the last of `steps`, which reached `state`: it must reach a state the spec's
  /// step for it reaches, or change nothing where the spec has no such step.
  func stepped(_ state: S, _ steps: [TakenStep], _ drawn: DrawnStep<S>) throws(Left) {
    guard !out, within(state) else {
      out = true
      left += 1
      return
    }
    let step = SpecStep(drawn)
    let projected = try self.projected(state)
    let allowed = self.allowed(step)
    let did = matching(allowed, projected, step: step)
    guard did.isEmpty else { return took(step, to: did) }
    // The spec has no such step here, and the code did nothing.
    if allowed.isEmpty, !matching(at, projected, step: nil).isEmpty { return }
    let detail = TLA.detail(
      allowed: shown(allowed, projected), before: shown(at, projected), did: projected)
    throw notAllowed(steps, detail, did: projected, step)
  }

  /// The step taken, from where the run was to `did`.
  private func took(_ step: SpecStep, to did: [String]) {
    for from in at { for to in did { reached.insert(Edge(from: from, to: to)) } }
    at = did
    taken[step.action, default: 0] += 1
    changed += 1
  }

  /// The state's variables, or why the run can't go on.
  private func projected(_ state: S) throws(Left) -> TLAState {
    do {
      return try variables(state)
    } catch {
      throw failing("proptastic: " + error.reason)
    }
  }

  /// What the run fails with: `message`, keyed on the spec's name, saying `more` once shown.
  func failing(_ message: String, more: Later = Later { "" }) -> Left {
    Left(message: message, key: "spec \(name)", more: more)
  }

  /// Those of `candidates` the code's state `projected` is, and whose `last` is `step`'s when one
  /// is given.
  private func matching(_ candidates: [String], _ projected: TLAState, step: SpecStep?) -> [String]
  {
    candidates.filter { id in
      guard let spec = graph.states[id], TLA.isState(spec, projected) else { return false }
      return step.map { step in step.isLast(spec["last"]) } ?? true
    }
  }

  /// The states the spec's edges for `step` reach from where the run is.
  private func allowed(_ step: SpecStep) -> [String] {
    var allowed: [String] = []
    for from in at {
      for to in graph.next[Graph.Taking(from: from, action: step.action)] ?? []
      where step.isLast(graph.states[to]?["last"]) && !allowed.contains(to) {
        allowed.append(to)
      }
    }
    return allowed
  }

  /// The spec's states `ids`, each its variables in `keys` only: what's shown of them.
  private func shown(_ ids: [String], _ keys: TLAState) -> [TLAState] {
    ids.compactMap { id in graph.states[id]?.filter { name, _ in keys[name] != nil } }
  }

  /// The failure of a step the spec doesn't allow, `step`, the last of `steps`: the step, then
  /// `detail`, said now; then which invariants the code's state, `did`, keeps, said once it's shown.
  private func notAllowed(_ steps: [TakenStep], _ detail: String, did: TLAState, _ step: SpecStep)
    -> Left
  {
    let invariants = self.invariants
    let variables = graph.variables
    let last = step.tla(models: invariants.config.modelValues)
    let more = Later {
      invariants.said(did, variables: variables, last: last).map { line in "\n" + line }.joined()
    }
    return failing(
      "does not follow \(named) (TLA+)\nstep \(steps.count) is not one spec \(name) allows: "
        + "\(steps.last?.said.shown.flat ?? "")\n" + detail, more: more)
  }
}

/// A step as the spec names it: its action, `reserve` as `Reserve`, and its arguments as plain
/// values, none when one has no plain kind: then no step of the spec with arguments is this one.
struct SpecStep {
  let action: String
  let plain: [TLA]?
  /// Its arguments as a failure shows them.
  let shown: [String]

  init<S>(_ drawn: DrawnStep<S>) {
    action = drawn.name.prefix(1).uppercased() + drawn.name.dropFirst()
    shown = drawn.arguments.map { argument in Proptastic.shown(argument).flat }
    let plain = drawn.arguments.compactMap(TLA.plain)
    self.plain = plain.count == drawn.arguments.count ? plain : nil
  }

  /// The step's `last` as a value, `<<"Reserve", "A">>`: an argument with no plain kind as a
  /// failure shows it, which TLA+ has no value of.
  var last: TLA {
    .seq([.text(action)] + (plain ?? shown.map(TLA.other)))
  }

  /// The step's `last` in TLA+, `<<"Reserve", A>>`: a string a model value of `models` written
  /// bare; an argument with no plain kind as a failure shows it.
  func tla(models: [String]) -> String {
    var parts = ["\"\(action)\""]
    for (place, shown) in shown.enumerated() {
      parts.append(plain.flatMap { plain in try? plain[place].written(models: models) } ?? shown)
    }
    return "<<" + parts.joined(separator: ", ") + ">>"
  }

  /// Whether the spec's `last`, `<<"Reserve", A>>`, is this step's: its action, and each argument
  /// the spec's value of its own kind (the `tlaValues` binding, E30).
  func isLast(_ last: TLA?) -> Bool {
    guard case .seq(let said) = last, case .text(let named) = said.first, let plain else {
      return false
    }
    let arguments = said.dropFirst()
    return named == action && arguments.count == plain.count
      && zip(arguments, plain).allSatisfy(TLA.isArgument)
  }
}

extension TLA {
  /// `{i=0, j=1}`: a state, for people.
  static func plainly(_ state: TLAState) -> String {
    TLA.sorted(state.map { name, value in TLA.Entry(name, value) }).plainly
  }

  /// `allowed …`, `did …` and, nearest the state the code reached, `differs …`: what the spec
  /// allowed from where the run was, what the code did, and what differs; with nothing allowed,
  /// what `changed` from the state before the step.
  static func detail(allowed: [TLAState], before: [TLAState], did: TLAState) -> String {
    let said =
      allowed.isEmpty
      ? "nothing: the spec has no such step here"
      : allowed.map(TLA.variables).joined(separator: " or ")
    let (label, nearest) = allowed.isEmpty ? ("changed", before) : ("differs", allowed)
    let found = nearest.map { spec in TLA.differences(from: spec, to: did) }
      .filter { found in !found.isEmpty }
      .min { one, other in one.count < other.count }
    let differs = found.map { found in "\n  \(label) " + found.joined(separator: " · ") } ?? ""
    return "  allowed \(said)\n  did     \(TLA.variables(did))\(differs)"
  }
}
