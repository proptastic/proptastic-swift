extension SpecFollowing: Floor {
  /// `followed spec Reserve 1 on 100 runs (TLC: 154 states, 57 of 204 edges reached) · actions
  /// Reserve 118 · … · left the model 0%`, then how sure it is of runs drawn as these were, from
  /// the `random` runs it passed, and a warning when over half the changing steps left the model.
  func claim(random: Int, pointed: Pointed, explain: Bool) -> String {
    let share = Self.share(left, of: changed + left)
    let claim =
      "followed \(named) on \(counted(runs, "run", "runs")) (TLC: \(grouped(graph.states.count)) "
      + "states, \(grouped(reached.count)) of \(grouped(graph.edges)) edges reached) · actions "
      + actions.listed(taken) + " · left the model \(share)%"
    let told = HowSure.told(random, of: .runs, pointed: pointed, explain: explain)
    return claim + told + Self.warned(share)
  }

  /// The spec's actions, as a pass counts them and the floor holds them.
  private var actions: SpecActions {
    SpecActions(spec: name, version: version, actions: graph.actions, unreachable: unreachable)
  }

  /// The share of `steps` that `left` is, in whole percent, rounded half up.
  static func share(_ left: Int, of steps: Int) -> Int {
    SpecActions.share(left, of: steps)
  }

  /// The warning a pass ends with when over half the changing steps, `share` of them, left the
  /// model; nothing otherwise.
  static func warned(_ share: Int) -> String {
    SpecActions.warned(share)
  }

  /// What the run fails with when an action never came up and isn't said to be unreachable, or
  /// came up though it's said to be, saying how to see it again (decision 77): the seed its runs
  /// were drawn from, `seed`, and the rerun line, `rerun`, where the host's command is known. Nil
  /// when neither is so.
  func floor(seed: Seed, rerun: String?) -> Unmet? {
    actions.floor(taken, runs: runs, seed: seed, rerun: rerun)
  }

  /// What a pass's event says of the spec: a model of the kind `TLA+`, which proves none, and each
  /// of its actions as an outcome, with the steps it took.
  var said: [(String, JSON)] {
    actions.said(taken)
  }
}

/// A spec's actions, as a pass counts the steps of each and the floor holds them: every action came
/// up, or `.unreachable` says why it can't.
struct SpecActions {
  /// The spec's name and version.
  let spec: String
  let version: String
  /// Its actions, in its order.
  let actions: [String]
  let unreachable: [Unreachable]

  /// Refused when `unreachable` names an action spec `name` hasn't, one of `actions`.
  static func refuse(_ unreachable: [Unreachable], of name: String, _ actions: [String])
    throws(ModelFailure)
  {
    if let unknown = unreachable.first(where: { said in !actions.contains(said.outcome) }) {
      throw ModelFailure(
        description: "proptastic: spec \(name) has no action \(unknown.outcome): it has "
          + actions.joined(separator: ", "))
    }
  }

  /// `Reserve 412 · Expire unreachable (no clock here)`: each action, as a pass says it, with the
  /// steps `taken` of each.
  func listed(_ taken: [String: Int]) -> String {
    actions.map { action in
      guard let why = why(action) else { return "\(action) \(grouped(Self.count(action, taken)))" }
      return "\(action) unreachable (\(why))"
    }.joined(separator: " · ")
  }

  /// How many steps `taken` of `action`, none when it never came up.
  static func count(_ action: String, _ taken: [String: Int]) -> Int {
    taken[action, default: 0]
  }

  /// Why `.unreachable` says `action` can't come up, if it does.
  func why(_ action: String) -> String? {
    unreachable.first { said in said.outcome == action }?.reason
  }

  /// The share of `steps` that `left` is, in whole percent, rounded half up.
  static func share(_ left: Int, of steps: Int) -> Int {
    steps == 0 ? 0 : (200 * left + steps) / (2 * steps)
  }

  /// The warning a pass ends with when over half the changing steps, `share` of them, left the
  /// model; nothing otherwise.
  static func warned(_ share: Int) -> String {
    share > 50
      ? "\n! most steps left the model: widen the constants TLC checked, or draw steps within them"
      : ""
  }

  /// What the run fails with when an action never came up in `runs` and isn't said to be
  /// unreachable, or came up though it's said to be, with the steps `taken` of each, saying how to
  /// see it again: the `seed` and the `rerun` line. Nil when neither is so.
  func floor(_ taken: [String: Int], runs: Int, seed: Seed, rerun: String?) -> Unmet? {
    let seeded = " (seed \(seed))"
    let again = rerun.map { line in "\n  rerun: " + line } ?? ""
    for action in actions {
      let count = Self.count(action, taken)
      if let said = why(action), count > 0 {
        return Unmet(
          name: action,
          message: "spec \(spec)'s action \(action) came up \(counted(count, "time", "times"))"
            + "\(seeded), but .unreachable said: \(said)\(again)")
      }
      if why(action) == nil, count == 0 {
        return Unmet(
          name: action,
          message:
            "spec \(spec)'s action \(action) never came up in \(counted(runs, "run", "runs"))"
            + "\(seeded), so following it said nothing of that step: widen the steps, or say why it "
            + "can't with .unreachable(\(Escaping.quoted(action)), \"…\")\(again)")
      }
    }
    return nil
  }

  /// What a pass's event says of the spec: a model of the kind `TLA+`, which proves none, and each
  /// of its actions as an outcome, with the steps `taken` of each.
  func said(_ taken: [String: Int]) -> [(String, JSON)] {
    let model: JSON = .object([
      ("name", .string(spec)), ("version", .string(version)), ("kind", .string("TLA+")),
      ("proved", .array([])),
    ])
    let outcomes = actions.map { action in
      var fields: [(String, JSON)] = [
        ("name", .string(action)), ("about", .null), ("count", .number(Self.count(action, taken))),
      ]
      if let why = why(action) { fields.append(("unreachable", .string(why))) }
      return JSON.object(fields)
    }
    return [("model", model), ("outcomes", .array(outcomes))]
  }
}

/// What a run follows checks after its tries, before a pass says it passed: a model's outcomes, or
/// a spec's actions.
protocol Floor: AnyObject {
  /// What a pass checked, and how sure it is from the `random` tries it passed, in its long form
  /// when `explain`, pointing to the guide the first time `pointed` is asked.
  func claim(random: Int, pointed: Pointed, explain: Bool) -> String

  /// What the run fails with when the tries said less than a pass would claim, saying how to see
  /// it again from `seed` and the `rerun` line; nil when they didn't.
  func floor(seed: Seed, rerun: String?) -> Unmet?

  /// What a pass's event says of what was followed.
  var said: [(String, JSON)] { get }

  /// Whether it judges the runs only once they all ran, so each is kept to run again.
  var judgesLater: Bool { get }

  /// Judges the runs once they all ran, where their steps weren't judged as they were taken
  /// (decision 110): whether one took a step that fails; from then on, each run is judged as it
  /// runs. Refused when it can't judge them.
  func failedLater() throws(ModelFailure) -> Bool
}

extension Floor {
  /// Each step is judged as it's taken, unless it says otherwise.
  var judgesLater: Bool { false }

  /// Never, where each step was judged as it was taken.
  func failedLater() throws(ModelFailure) -> Bool { false }
}

extension Following: Floor {}
