/// Why a property failed though no input broke its check, as its event says it (decision 218).
enum Inconclusive: String {
  /// It failed a health check (decision 46).
  case healthCheck
  /// It discarded ten tries for each it was to check.
  case gaveUp
  /// A label `require` asked for was too rare, or untold with `PROPTASTIC_INCOMPLETE=fail`.
  case coverage
  /// A model's outcome or a spec's action never came up, or came up though `.unreachable`.
  case outcomes
  /// A check made once the tries ran failed, and no try fails when it runs again.
  case flaky
}

/// What a run fails with where what it followed said less than a pass would claim: the outcome or
/// the action it's about, and the whole message.
struct Unmet: Equatable {
  let name: String
  let message: String
}

extension Run {
  /// Fails the run with no counterexample, as no one input broke its check: says `message`,
  /// painted where colour is on, and writes its event.
  func inconclusive(
    _ why: Inconclusive, _ names: [String], after made: TriesMade, _ message: String
  ) {
    reporting.say(painted(message))
    ended(why, names, after: made, message)
  }

  /// Writes the event of a failure with no counterexample (decision 218): `why`, the `names` it's
  /// about, the tries `made` says passed and were discarded, and its `message`, unpainted.
  func ended(_ why: Inconclusive, _ names: [String], after made: TriesMade, _ message: String) {
    kept?.write(
      "property-inconclusive",
      [
        ("why", .string(why.rawValue)), ("names", .array(names.map(JSON.string))),
        ("tries", .number(made.tries)), ("discarded", .number(made.discarded)),
        ("seed", .string(seed.description)), ("rerun", .optional(rerun(from: seed))),
        ("durationMs", .number(milliseconds)), ("rendered", .string(message)),
      ])
  }
}
