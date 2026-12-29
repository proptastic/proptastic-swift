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
  /// It couldn't visit every state, or two runs to one state went on from it differently.
  case states
}

/// What a run fails with where what it followed said less than a pass would claim: the outcome or
/// the action it's about, and the whole message.
struct Unmet: Equatable {
  let name: String
  let message: String
}

/// How a try went, once the search over every state, if it's one's, was told.
enum Told {
  case went(Ending)
  /// It failed past what the search asked for, which leaves that for a shorter run.
  case left
  /// The run ended, which was said.
  case stopped
}

extension Run {
  /// Whether a run of a search over every state may walk on: a spec the steps follow, and a label a
  /// run marks, need each to take one way.
  var mayWalk: Bool { following == nil && labels.isEmpty }

  /// Whether `source` refused its draw, which is said.
  func refused(_ source: Source) -> Bool {
    guard let refusal = source.refusal else { return false }
    reporting.say(refusal)
    return true
  }

  /// Where the try `source` drew after `count` was found to fail, the end of its tries logged.
  func ended(_ sources: Sources, failing source: Source, after count: Count) -> Found {
    log(sources.ended(failing: source, after: count), entries: sources.entries)
    return sources.found(after: count, on: source)
  }

  /// Tells `sources`' search over every state how the run it asked for went, on `source`, unless it
  /// was the corpus's: how it then ends, counting in `count` the runs it was past its first, as
  /// ``Sources/went(_:_:)`` says; or `.stopped` once the search can't say it visited every state,
  /// which fails the run.
  func visited(
    _ sources: inout Sources, _ source: Source, _ ending: Ending, after count: inout Count
  ) -> Told {
    guard count.tried + count.discarded >= sources.entries.count else { return .went(ending) }
    do throws(StateSearch.Stopped) {
      let (went, more) = try sources.went(source, ending)
      count.tried += more
      return went.map(Told.went) ?? .left
    } catch {
      inconclusive(.states, [], after: count.made, error.message(shown, width: width))
      return .stopped
    }
  }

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
