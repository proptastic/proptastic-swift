import Foundation

/// A failure as it's reported: the check's own message, the header, the input, and the lines
/// that pin it and run it again.
struct Failure {
  var message: String
  var header: String
  var input: Input
  /// Whether its input was shrunk.
  var shrunk = false
  /// Whether its input passed when it ran again.
  var flaky = false
  /// The places of the draws that fail whatever their value (decision 60).
  var free: [Int] = []
  /// The seed the pin line falls back on where the input has no source form; nil for a pinned
  /// example, which has no pin line.
  var seed: Seed?
  /// The tz database its saved counterexample was saved under; nil where no saved one failed, or
  /// it drew no region zone.
  var savedUnder: String?
  /// Whether its input is a replay token's, which no seed drew, so only its own source pins it.
  var replayed = false
  /// The line that runs its input alone, from its replay token, where it's printed.
  var replay: String?
  /// The rerun line, where the host's command is known and the chain doesn't fix the seed.
  var rerun: String?
  /// A stateful test's steps, which it shows and pins in place of the input.
  var trace: Trace?
  /// Where the check failed in the test's source; nil where that isn't known.
  var location: ManifestProperty.Place?
  /// What the tries before it marked with `classify`, under the report: a blank line and the
  /// table, or nothing.
  var statistics = ""

  /// The drawn values, one after another, on one line, each after its name where it has one; or
  /// a stateful test's steps, numbered.
  var shown: String { trace?.text ?? input.shown.map(\.flat).joined(separator: ", ") }

  /// The pin line's source: the input's, or a stateful test's steps'; nil without a source form.
  var pin: Spelled? {
    guard let trace else { return input.pin }
    return trace.source
  }

  /// What the event's `assertion` says: for a step's own failure the line that names the step, as
  /// Java's says it; else the message.
  var assertion: String { trace?.line ?? message }

  /// The facts under the header, in order (decision 14): the counterexample, under `shrunk
  /// counterexample` where it was shrunk, or a stateful test's `steps`; the draws that fail
  /// whatever their value; the tz database a region zone's rules came from (decision 91); the pin
  /// line; the replay line, where neither the pin nor the seed brings the input back (decision
  /// 226); then the rerun line. Each value is broken to fit four spaces in from `width`, as it is
  /// when the facts stack.
  func facts(width: Int) -> [Fact] {
    let what = trace == nil ? "counterexample" : "steps"
    let value = trace?.text ?? counterexampleText(input.shown, width: width - 4)
    var facts = [Fact(key: shrunk ? "shrunk " + what : what, value: value)]
    if !free.isEmpty {
      facts.append(Fact(key: "fails for any", value: failsForAny.joined(separator: ", ")))
    }
    if let tzdb = input.tzdb { facts.append(Fact(key: "tzdb", value: tzdb)) }
    if let pinned = pinned(width: width - 4) { facts.append(pinned) }
    if let replay { facts.append(Fact(key: "replay", value: replay)) }
    if let rerun { facts.append(Fact(key: "rerun", value: rerun)) }
    return facts
  }

  /// The pin line's fact, broken to fit `width`; or, where a value has no source form, the seed
  /// (decision 20). None for a pinned example, or where neither a seed nor a source gives the input.
  private func pinned(width: Int) -> Fact? {
    guard seed != nil || replayed else { return nil }
    guard let pin else {
      guard let seed else { return nil }
      return Fact(key: "pin it", value: ".seed(\(seed))", note: "no source form for this input")
    }
    let rendered = pin.rendered(from: 0, indent: 0, width: width)
    return Fact(key: "pin it", value: rendered, note: trace?.note ?? "")
  }

  /// proptastic's report, as the failure prints it after the check's message, plain: the header,
  /// the facts, and its warnings.
  func rendered(width: Int) -> String {
    block(header, facts: facts(width: width), warnings: warnings, width: width) + statistics
  }

  /// The draws that fail whatever their value, as `fails for any:` names them (decision 60).
  var failsForAny: [String] { free.map { place in drawName(place, of: input.names) } }

  /// The `!` lines under the facts: a flaky one's warning; that a saved one's zones may have other
  /// rules now; then, for an input a run found, not a pinned example, how to name a draw it has no
  /// name for (decision 187). A stateful test's steps are its one draw, so need no such line.
  var warnings: [String] {
    let unnamed = seed == nil && !replayed ? nil : unnamedWarning(input.names, free: free)
    let moved = savedUnder.flatMap { saved in
      replayed ? otherTzdbOfToken(saved, now: tzdb) : otherTzdb(saved, now: tzdb)
    }
    return (flaky ? [flakyWarning] : []) + (moved.map { line in [line] } ?? [])
      + (unnamed.map { line in [line] } ?? [])
  }

  /// What every failure's event says: whether it shrank or was flaky, the input, the check's
  /// message.
  var said: [(String, JSON)] {
    [
      ("shrunk", .bool(shrunk)), ("flaky", .bool(flaky)),
      ("counterexample", .object([("text", .string(shown)), ("values", .array(values))])),
    ]
  }

  /// Each draw as an event lists it; a stateful test's steps as one, with no name. Either way its
  /// whole numbers are in decimal, as they are (decision 188).
  private var values: [JSON] {
    guard let trace else { return input.said }
    return [.object([("name", .null), ("text", .string(trace.text(raw: true)))])]
  }
}

/// What a counterexample saved under the tz database `saved` warns when it fails again under `now`:
/// a zone's rules, and so the value its choices draw, may differ; nil when they're the same.
func otherTzdb(_ saved: String, now: String) -> String? {
  guard saved != now else { return nil }
  return
    "saved under tzdb \(saved), replayed under \(now): a zone's rules may have changed, and with "
    + "them the value its choices draw"
}

/// What the input of a replay token made under the tz database `made` warns when it's replayed under
/// `now`, as ``otherTzdb(_:now:)`` does of a saved one; nil when they're the same.
func otherTzdbOfToken(_ made: String, now: String) -> String? {
  guard made != now else { return nil }
  return
    "the token was made under tzdb \(made) and replayed under \(now): a zone's rules may have "
    + "changed, and with them the value its choices draw"
}

extension Failure {
  /// A failure of `fault`, under `header`, on `input`: led by the fault's lead, and showing and
  /// pinning a stateful test's steps in place of the input.
  init(_ fault: Fault, header: String, input: Input) {
    self.init(message: fault.lead + (fault.trace?.later ?? ""), header: header, input: input)
    trace = fault.trace
    location = fault.location
  }
}

/// An input a run found failing, rather than a pinned example: its choices, the seed they came
/// from, the tries up to it, that one included, and whether it was a corpus entry.
struct Found {
  var choices: Choices
  var seed: Seed
  var tries: Int
  var discarded: Int
  var fromCorpus: Bool
  /// Whether it passed when it ran again.
  var flaky = false
  /// Whether it was shrunk, and how many candidates shrinking kept.
  var shrunk = false
  var steps = 0
  /// Whether a coverage-guided search found it, whose tries its header counts as a search's.
  var searched = false
  /// What it failed on where no try found it, `on its saved counterexample`; nil where one did.
  var failedOn: String?
  /// Whether it's the input of the replay token the run was given (decision 226).
  var replayed = false

  /// Whether its seed draws it again: not what this machine kept, a search or a replay token.
  var seeded: Bool { failedOn == nil && !fromCorpus && !searched }

  /// The tries before it that passed, and those discarded.
  var before: TriesMade { TriesMade(tries: tries - 1, discarded: discarded) }

  /// What heads it for an agent: how many tries found it, or what it failed on, and the seed, where
  /// one drew it.
  var verdict: String {
    if replayed { return "a property failed on the replayed input" }
    let how = failedOn ?? "after \(counted(tries, "try", "tries"))"
    return "a property failed \(how) · seed \(seed)"
  }
}

/// Where each try's choices come from: the corpus's entries first, then every value where the
/// property runs them all, else the stream the seed keys on the test's name.
struct Sources {
  var stream: SplitMix64
  let entries: [Entry]
  /// Every value's choices, where the property runs them all.
  let every: [Choices]?
  /// The search over every state its steps reach, where the property visits them all.
  private(set) var states: StateSearch?
  /// How many tries to make: the corpus's entries are among the tries; but in the `pr` profile,
  /// or with no tries asked for, as a replay asks, every entry, then the tries; with every value,
  /// every entry and then every value.
  var limit: Int
  let seed: Seed
  /// The climbs toward each `target` label's highest score.
  var targeting: Targeting
  /// The tries that ran, in order, to run again where what's followed judges them once they all ran
  /// (decision 110): none where it judges each as it runs, or nothing's followed, as a run may make
  /// millions.
  var ran: [Found] = []
  /// Whether what's followed, if anything, judges the tries once they all ran.
  private let judgedLater: Bool
  /// Random tries that passed, for `nondeterministic` to run some again (decision 160).
  var atRandom = Spaced<Found>()
  /// The health checks over the first random draws (decision 46).
  var health = Health()
  /// The labels `require` asked for that the tries couldn't tell at the cap (decision 107).
  var incomplete: [Unsure] = []
  /// How many of the tries that passed were drawn afresh: not the corpus's entries, every value
  /// where the property runs them all, or a step of a `target` label's climb (decision 41).
  private(set) var drawn = 0

  /// The sources of `run`'s tries, drawn from `seed`, the run's own unless said, with `every`
  /// value where the property runs them all.
  init(_ run: Run, seed: Seed? = nil, every: [Choices]? = nil) {
    let seed = seed ?? run.seed
    stream = SplitMix64(seed: streamSeed(seed, name: run.name))
    let entries = run.kept?.entries() ?? []
    self.entries = entries
    self.every = every
    judgedLater = run.following?.judgesLater == true
    let counted = run.settings.profile != .pr && run.tries > 0
    let random = counted ? run.tries : entries.count + run.tries
    limit = every.map { all in entries.count + all.count } ?? random
    self.seed = seed
    targeting = Targeting(seed: seed)
  }

  /// Visits every state, told by `places`, in at most `most` runs, once the corpus's entries ran.
  mutating func visit(_ places: Places, most: Int) {
    states = StateSearch(places, most: most, walksAfter: places.walksAfter)
    limit = entries.count + StateSearch.limit(most)
  }

  /// The search, if there is one, told how the run it asked for went, on `source`, as `ending`
  /// says: how the run then ends, a failure met on a walk failing it when it's made again; nil where
  /// it failed past what it was asked for, which the search leaves for a shorter run; and how many
  /// runs it was past its first, as one that walked on is one for each way it took.
  mutating func went(_ source: Source, _ ending: Ending) throws(StateSearch.Stopped) -> (
    ending: Ending?, more: Int
  ) {
    guard var search = states else { return (ending, 0) }
    defer { states = search }
    if case .failed(let fault) = ending {
      let ways = search.failed(source.drawn, fault)
      return (ways > 0 ? nil : ending, ways)
    }
    if let broken = search.broken { return (.failed(broken), 0) }
    return (ending, try search.went(source.taken, ended: ending.ran))
  }

  /// Whether the search failed on a walk, so that's still how it ends, its budget spent.
  mutating func breaks() -> Bool { states?.breaks() ?? false }

  /// How the running file names the next try: by the seed and its number, or, for one of every
  /// value or of every state, which no seed draws, by its choices.
  func trying(after count: Count, _ run: Run) -> Trying {
    let made = count.tried + count.discarded
    let place = made - entries.count
    if place >= 0, let states { return .choices(Choices(states.next)) }
    if place >= 0, let every { return .choices(every[place]) }
    return .random(seed: run.seed, index: made)
  }

  /// Whether a try is left after those `count` says were made: until as many as there may be were,
  /// or, where every value runs, every value has; or, where every state is visited, until the
  /// search is done, which keeps to its own limit, but for the runs that show why it stops.
  func more(after count: Count) -> Bool {
    if let states { return !states.done }
    guard count.tried < limit else { return false }
    return every.map { all in count.tried + count.discarded < entries.count + all.count } ?? true
  }

  /// The next try's source, after the tries `count` says were made, while there are `more`: from
  /// a quarter of the way in, once a try has scored, a step of a `target` label's climb (decision
  /// 177). A run of steps to every state may walk on where it `mayWalk`.
  mutating func next(after count: Count, mayWalk: Bool = false) -> Source {
    let made = count.tried + count.discarded
    if made < entries.count { return .replay(entries[made].choices) }
    if let states {
      let source = Source.replay(states.next)
      source.followed = self.states?.follows(mayWalk) == true
      return source
    }
    guard let every else {
      let climbing = targeting.started && count.tried >= limit / 4
      return climbing ? .replay(targeting.next()) : .random(stream.next())
    }
    return .replay(every[made - entries.count])
  }

  /// How many of the tries `count` says were made were the corpus's entries.
  func fromCorpus(after count: Count) -> Int {
    min(entries.count, count.tried + count.discarded)
  }

  /// A try that drew from `source` passed: counted in `count`, and among those `drawn` where it
  /// was drawn afresh, and kept with the tries that ran.
  mutating func passed(_ count: inout Count, on source: Source) {
    if judgedLater { ran.append(found(after: count, on: source)) }
    if source.afresh {
      let passed = found(after: count, on: source)
      atRandom.add(passed)
    }
    count.tried += 1
    drawn += source.afresh ? 1 : 0
  }

  /// The input `source` drew, which failed after the tries `count` says passed.
  func found(after count: Count, on source: Source) -> Found {
    Found(
      choices: source.choices, seed: seed, tries: count.tried + 1, discarded: count.discarded,
      fromCorpus: count.tried + count.discarded < entries.count)
  }
}

extension Run {
  /// How long it has run, in milliseconds.
  var milliseconds: Int { Int(Date().timeIntervalSince(started) * 1000) }

  /// Reports a pinned example's failure, `example` counting from 1, and writes its event.
  func failed(_ failure: Failure, example: Int) {
    report(failure, verdict: "a pinned example failed")
    let fields = [("example", JSON.number(example))] + failure.said
    kept?.write(
      "property-failed",
      fields + [
        ("assertion", .string(failure.assertion)),
        ("rendered", .string(failure.rendered(width: width))),
      ])
  }

  /// Reports a failure on an input the run found, saves its counterexample, adds it to the corpus
  /// when each one is recorded, and writes its event with the counterexample's id and its replay
  /// token. A replay token's input isn't added to the corpus, and no seed drew it.
  func failed(_ reported: Failure, found: Found) {
    let token = Token(of: property, found.choices, tzdb: reported.input.tzdb)
    let failure = brought(reported, found, token)
    report(failure, verdict: found.verdict)
    guard let kept else { return }
    let id = kept.save(found.choices, seed: found.seed, tzdb: failure.input.tzdb)
    if !found.replayed { kept.add(found.choices, input: failure.shown) }
    let counted: [(String, JSON)] = [
      ("id", .string(id)), ("tries", .number(found.tries)), ("discarded", .number(found.discarded)),
      ("shrinkSteps", .number(found.steps)), ("fromCorpus", .bool(found.fromCorpus)),
      ("seed", .string(found.seed.description)),
    ]
    let after: [(String, JSON)] =
      [
        ("failsForAny", .array(failure.failsForAny.map(JSON.string))),
        ("assertion", .string(failure.assertion)),
        ("statistics", labels.recorded),
      ] + sized + [
        ("durationMs", .number(milliseconds)),
        ("rendered", .string(failure.rendered(width: width))),
        ("pin", .optional(failure.pin?.flat)),
        ("rerun", .optional(failure.rerun)),
        ("token", .optional(token?.description)),
        ("location", failure.location.map(\.json) ?? .null),
      ]
    kept.write("property-failed", counted + failure.said + after)
  }

  /// `reported` with what brings its input back: `found`'s seed and the line that reruns from it,
  /// unless a replay token gave it; and the line that replays its `token`, where that's printed.
  private func brought(_ reported: Failure, _ found: Found, _ token: Token?) -> Failure {
    var failure = reported
    failure.replayed = found.replayed
    if !found.replayed {
      failure.seed = found.seed
      failure.rerun = rerun(from: found.seed)
    }
    failure.replay = replay(token, of: found, pinned: failure.pin != nil)
    return failure
  }

  /// Writes the event of a property that passed `count`'s tries, drawn from `sources`: its tries,
  /// corpus entries among them, the budget when that ran out first, each `target` label's best
  /// score where any try scored, how sure it is, and the model it followed; or, where that model's
  /// outcomes say the pass would claim too much, fails. A budget that ran out is warned of last.
  /// Whether it passed.
  @discardableResult
  func passed(_ count: Count, _ sources: Sources, ranOut: RanOut? = nil) -> Bool {
    let scored = sources.targeting.bests.map { best in (best.label, JSON.decimal(best.score)) }
    let targeted: [(String, JSON)] = scored.isEmpty ? [] : [("targets", .object(scored))]
    let budget = ranOut.map { cut in [("budget", JSON.string(Budget.said(cut.budget)))] } ?? []
    var fields: [(String, JSON)] =
      [
        ("tries", .number(count.tried)), ("discarded", .number(count.discarded)),
        ("seed", .string(seed.description)),
        ("corpus", .number(sources.fromCorpus(after: count))),
        ("profile", .string(settings.profile.rawValue)),
      ] + budget + [("statistics", labels.recorded)] + sized + targeted
      + [("durationMs", .number(milliseconds))] + HowSure.said(sources.drawn, of: unit)
      + unsure(sources.incomplete)
    if let following {
      guard let followed = followed(following, random: sources.drawn, after: count)
      else { return false }
      fields += followed
    }
    if let ranOut { reporting.warn(budgetLine(ranOut, count)) }
    kept?.write("property-passed", fields)
    return true
  }

  /// The sizes the counted tries drew, as an event records them, under `sizes`; nothing when no
  /// sized value was drawn.
  var sized: [(String, JSON)] {
    sizes.recorded.map { rows in [("sizes", rows)] } ?? []
  }

  /// The labels still unsure at the cap as a pass's event records them, under `incomplete`;
  /// nothing when every label was told.
  private func unsure(_ labels: [Unsure]) -> [(String, JSON)] {
    guard !labels.isEmpty else { return [] }
    return [
      ("incomplete", .array(labels.map { label in label.recorded(certainty: settings.certainty) }))
    ]
  }
}

extension Property {
  /// The counterexample the last run saved, first: it fails the property again, and is reported
  /// as the failure, or it goes. Whether the property goes on to its tries.
  func savedPasses(_ run: Run, _ body: @escaping (repeat each Value) throws -> Void) async -> Bool {
    guard let saved = run.saved else { return true }
    let source = Source.replay(saved.choices)
    let input = draw(source)
    let trying = Trying.choices(saved.choices)
    guard
      case .failed(let bug) = await triedOnce(run, source, trying, { try body(repeat each input) })
    else {
      run.kept?.passedSaved()
      return true
    }
    let seed = Seed(saved.seed)
    let header = "\(run.shown) failed on its saved counterexample (seed \(seed))"
    let found = Found(
      choices: source.choices, seed: seed, tries: 0, discarded: 0, fromCorpus: false,
      failedOn: "on its saved counterexample")
    let written = self.input(drawn(repeat each input), noting: source.choices)
    var failure = Failure(bug, header: header, input: written)
    failure.savedUnder = saved.tzdb
    run.failed(failure, found: found)
    return false
  }
}
