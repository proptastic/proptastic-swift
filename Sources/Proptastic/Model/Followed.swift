extension Following {
  /// `followed model Trading.reserve 0.1.0 on 1,000 tries (Lean; proved reserve_keeps_within) ·
  /// outcomes approved 640 · rejected 360`: what a pass checked, and which version of the model
  /// (decision 37); then, when any of the tries was drawn at random, how sure it is of inputs drawn
  /// as these were, from the `random` tries it passed, and the guide the first time `pointed` is
  /// asked, in its long form when `explain` (decision 41).
  func claim(random: Int, pointed: Pointed, explain: Bool) -> String {
    let hello = session.hello
    let proved = hello.proved.isEmpty ? "" : "; proved " + hello.proved.joined(separator: ", ")
    let outcomes = hello.outcomes.map { outcome in
      guard let why = why(outcome.name) else {
        return "\(outcome.name) \(grouped(counts[outcome.name, default: 0]))"
      }
      return "\(outcome.name) unreachable (\(why))"
    }
    let claim =
      "followed \(session.named) on \(counted(tries, "try", "tries")) (\(session.kind)\(proved))"
      + " · outcomes " + outcomes.joined(separator: " · ")
    return claim + HowSure.told(random, pointed: pointed, explain: explain)
  }

  /// What the run fails with when an outcome the model names never came up and isn't said to be
  /// unreachable, or one said to be unreachable came up: either way the tries said less than a
  /// pass would claim. Each says how to see it again (decision 77): the seed its tries were drawn
  /// from, `seed`, and the rerun line, `rerun`, where the host's command is known. Nil when
  /// neither is so.
  func floor(seed: Seed, rerun: String?) -> Unmet? {
    let name = session.hello.name
    let seeded = " (seed \(seed))"
    let again = rerun.map { line in "\n  rerun: " + line } ?? ""
    for outcome in session.hello.outcomes {
      let count = counts[outcome.name, default: 0]
      if let said = why(outcome.name), count > 0 {
        return Unmet(
          name: outcome.name,
          message: "model \(name)'s outcome \(outcome.name) came up "
            + "\(counted(count, "time", "times"))\(seeded), but .unreachable said: \(said)\(again)")
      }
      if why(outcome.name) == nil, count == 0 {
        let about = outcome.about.map { about in " (\(about))" } ?? ""
        return Unmet(
          name: outcome.name,
          message: "model \(name)'s outcome \(outcome.name)\(about) never came up in "
            + "\(counted(tries, "try", "tries"))\(seeded), so following it said nothing of that "
            + "case: widen the domains, or say why it can't with "
            + ".unreachable(\(Escaping.quoted(outcome.name)), \"…\")\(again)")
      }
    }
    return nil
  }

  /// What a pass's event says of the model it followed and its outcomes, in the model's order,
  /// with what the tries reached.
  var said: [(String, JSON)] {
    let hello = session.hello
    let model: JSON = .object([
      ("name", .string(hello.name)), ("version", .optional(session.version)),
      ("kind", .string(session.kind)), ("proved", .array(hello.proved.map(JSON.string))),
    ])
    let outcomes = hello.outcomes.map { outcome in
      var fields: [(String, JSON)] = [
        ("name", .string(outcome.name)), ("about", .optional(outcome.about)),
        ("count", .number(counts[outcome.name, default: 0])),
      ]
      if let why = why(outcome.name) { fields.append(("unreachable", .string(why))) }
      if let input = smallest[outcome.name] { fields.append(("smallest", .string(input))) }
      return JSON.object(fields)
    }
    return [("model", model), ("outcomes", .array(outcomes))]
  }
}

extension Run {
  /// What a pass's event says of the model it's `following`, its claim told, painted where colour
  /// is on, the `random` tries among those `count` says it passed; or nil, the run failed, when the model's
  /// outcomes say the pass would claim more than the tries showed.
  func followed(_ following: any Floor, random: Int, after count: Count) -> [(String, JSON)]? {
    if let unmet = following.floor(seed: seed, rerun: rerun(from: seed)) {
      inconclusive(.outcomes, [unmet.name], after: count.made, unmet.message)
      return nil
    }
    tell(following.claim(random: random, pointed: HowSure.pointed, explain: settings.explain))
    return following.said
  }
}
