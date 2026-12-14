extension SpecFollowing: Floor {
  /// `followed spec Reserve 1 on 100 runs (TLC: 154 states, 57 of 204 edges reached) · actions
  /// Reserve 118 · … · left the model 0%`, then how sure it is of runs drawn as these were, from
  /// the `random` runs it passed, and a warning when over half the changing steps left the model.
  func claim(random: Int, pointed: Pointed) -> String {
    let share = Self.share(left, of: changed + left)
    let claim =
      "followed \(named) on \(counted(runs, "run", "runs")) (TLC: \(grouped(graph.states.count)) "
      + "states, \(grouped(reached.count)) of \(grouped(graph.edges)) edges reached) · actions "
      + actions + " · left the model \(share)%"
    return claim + HowSure.told(random, of: .runs, pointed: pointed) + Self.warned(share)
  }

  /// The warning a pass ends with when over half the changing steps, `share` of them, left the
  /// model; nothing otherwise.
  static func warned(_ share: Int) -> String {
    share > 50
      ? "\n! most steps left the model: widen the constants TLC checked, or draw steps within them"
      : ""
  }

  /// `Reserve 412 · Expire unreachable (no clock here)`: each action, as a pass says it.
  private var actions: String {
    graph.actions.map { action in
      guard let why = why(action) else { return "\(action) \(grouped(count(action)))" }
      return "\(action) unreachable (\(why))"
    }.joined(separator: " · ")
  }

  /// How many steps `action` took.
  func count(_ action: String) -> Int {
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

  /// What the run fails with when an action never came up and isn't said to be unreachable, or
  /// came up though it's said to be, saying how to see it again (decision 77): the seed its runs
  /// were drawn from, `seed`, and the rerun line, `rerun`, where the host's command is known. Nil
  /// when neither is so.
  func floor(seed: Seed, rerun: String?) -> String? {
    let seeded = " (seed \(seed))"
    let again = rerun.map { line in "\n  rerun: " + line } ?? ""
    for action in graph.actions {
      let count = count(action)
      if let said = why(action), count > 0 {
        return "spec \(name)'s action \(action) came up \(counted(count, "time", "times"))"
          + "\(seeded), but .unreachable said: \(said)\(again)"
      }
      if why(action) == nil, count == 0 {
        return "spec \(name)'s action \(action) never came up in \(counted(runs, "run", "runs"))"
          + "\(seeded), so following it said nothing of that step: widen the steps, or say why it "
          + "can't with .unreachable(\(Escaping.quoted(action)), \"…\")\(again)"
      }
    }
    return nil
  }

  /// What a pass's event says of the spec: a model of the kind `TLA+`, which proves none, and each
  /// of its actions as an outcome, with the steps it took.
  var said: [(String, JSON)] {
    let model: JSON = .object([
      ("name", .string(name)), ("version", .string(version)), ("kind", .string("TLA+")),
      ("proved", .array([])),
    ])
    let outcomes = graph.actions.map { action in
      var fields: [(String, JSON)] = [
        ("name", .string(action)), ("about", .null), ("count", .number(count(action))),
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
  /// What a pass checked, and how sure it is from the `random` tries it passed, pointing to the
  /// guide the first time `pointed` is asked.
  func claim(random: Int, pointed: Pointed) -> String

  /// What the run fails with when the tries said less than a pass would claim, saying how to see
  /// it again from `seed` and the `rerun` line; nil when they didn't.
  func floor(seed: Seed, rerun: String?) -> String?

  /// What a pass's event says of what was followed.
  var said: [(String, JSON)] { get }
}

extension Following: Floor {}
