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
  /// The draws that fail whatever their value, by name (decision 60).
  var failsForAny: [String] = []
  /// The seed the pin line falls back on where the input has no source form; nil for a pinned
  /// example, which has no pin line.
  var seed: Seed?
  /// The rerun line, where the host's command is known and the chain doesn't fix the seed.
  var rerun: String?

  /// The drawn values, one after another, on one line, each after its name where it has one.
  var shown: String { input.shown.map(\.flat).joined(separator: ", ") }

  /// The facts under the header, in order (decision 14): the counterexample, under `shrunk
  /// counterexample` where it was shrunk; the draws that fail whatever their value; the pin line;
  /// then the rerun line. Each value is broken
  /// to fit four spaces in from `width`, as it is when the facts stack.
  func facts(width: Int) -> [Fact] {
    let key = shrunk ? "shrunk counterexample" : "counterexample"
    var facts = [Fact(key: key, value: counterexampleText(input.shown, width: width - 4))]
    if !failsForAny.isEmpty {
      facts.append(Fact(key: "fails for any", value: failsForAny.joined(separator: ", ")))
    }
    if let seed { facts.append(pinned(seed, width: width - 4)) }
    if let rerun { facts.append(Fact(key: "rerun", value: rerun)) }
    return facts
  }

  /// The pin line's fact, broken to fit `width`; or, where a value has no source form, the seed
  /// (decision 20).
  private func pinned(_ seed: Seed, width: Int) -> Fact {
    guard let pin = input.pin else {
      return Fact(key: "pin it", value: ".seed(\(seed))", note: "no source form for this input")
    }
    return Fact(key: "pin it", value: pin.rendered(from: 0, indent: 0, width: width))
  }

  /// proptastic's report, as the failure prints it after the check's message, plain: the header,
  /// the facts, and a flaky one's warning.
  func rendered(width: Int) -> String {
    block(header, facts: facts(width: width), warnings: flaky ? [flakyWarning] : [], width: width)
  }

  /// What every failure's event says: whether it shrank or was flaky, the input, the check's
  /// message.
  var said: [(String, JSON)] {
    [
      ("shrunk", .bool(shrunk)), ("flaky", .bool(flaky)),
      ("counterexample", .object([("text", .string(shown)), ("values", .array(input.said))])),
    ]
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
}

/// Where each try's choices come from: the corpus's entries first, then every value where the
/// property runs them all, else the stream the seed keys on the test's name.
struct Sources {
  var stream: SplitMix64
  let entries: [Entry]
  /// Every value's choices, where the property runs them all.
  let every: [Choices]?
  /// How many tries to make: the corpus's entries are among the tries, or the tries alone when
  /// there are none; with every value, every entry and then every value.
  let limit: Int
  let seed: Seed
  /// The climbs toward each `target` label's highest score.
  var targeting: Targeting

  init(_ run: Run, every: [Choices]? = nil) {
    stream = SplitMix64(seed: streamSeed(run.seed, name: run.name))
    let entries = run.kept?.entries() ?? []
    self.entries = entries
    self.every = every
    let random = run.tries > 0 ? run.tries : entries.count
    limit = every.map { all in entries.count + all.count } ?? random
    seed = run.seed
    targeting = Targeting(seed: run.seed)
  }

  /// The next try's source, after the tries `count` says were made: from a quarter of the way in,
  /// once a try has scored, a step of a `target` label's climb (decision 177); nil once every
  /// value ran.
  mutating func next(after count: Count) -> Source? {
    let made = count.tried + count.discarded
    if made < entries.count { return .replay(entries[made].choices) }
    guard let every else {
      let climbing = targeting.started && count.tried >= limit / 4
      return climbing ? .replay(targeting.next()) : .random(stream.next())
    }
    let value = made - entries.count
    return value < every.count ? .replay(every[value]) : nil
  }

  /// How many of the tries `count` says were made were the corpus's entries.
  func fromCorpus(after count: Count) -> Int {
    min(entries.count, count.tried + count.discarded)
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
    report(failure)
    let fields = [("example", JSON.number(example))] + failure.said
    kept?.write(
      "property-failed",
      fields + [
        ("assertion", .string(failure.message)),
        ("rendered", .string(failure.rendered(width: width))),
      ])
  }

  /// Reports a failure on an input the run found, saves its counterexample, adds it to the corpus
  /// when each one is recorded, and writes its event with the counterexample's id.
  func failed(_ reported: Failure, found: Found) {
    var failure = reported
    failure.seed = found.seed
    failure.rerun = rerun(from: found.seed)
    report(failure)
    guard let kept else { return }
    let id = kept.save(found.choices, seed: found.seed)
    kept.add(found.choices, input: failure.shown)
    let counted: [(String, JSON)] = [
      ("id", .string(id)), ("tries", .number(found.tries)), ("discarded", .number(found.discarded)),
      ("shrinkSteps", .number(found.steps)), ("fromCorpus", .bool(found.fromCorpus)),
      ("seed", .string(found.seed.description)),
    ]
    let after: [(String, JSON)] = [
      ("failsForAny", .array(failure.failsForAny.map(JSON.string))),
      ("assertion", .string(failure.message)),
      ("statistics", .object([])), ("durationMs", .number(milliseconds)),
      ("rendered", .string(failure.rendered(width: width))),
      ("pin", .optional(failure.input.pin?.flat)),
      ("rerun", .optional(failure.rerun)),
      ("location", .null),
    ]
    kept.write("property-failed", counted + failure.said + after)
  }

  /// Writes the event of a property that passed: its tries, corpus entries among them, and each
  /// `target` label's best score, where any try scored.
  func passed(_ count: Count, corpus: Int, targets: [(label: String, score: Double)] = []) {
    let scored = targets.map { best in (best.label, JSON.decimal(best.score)) }
    let fields: [(String, JSON)] = [
      ("tries", .number(count.tried)), ("discarded", .number(count.discarded)),
      ("seed", .string(seed.description)), ("corpus", .number(corpus)),
      ("profile", .string("local")), ("statistics", .object([])),
    ]
    let targeted: [(String, JSON)] = scored.isEmpty ? [] : [("targets", .object(scored))]
    kept?.write("property-passed", fields + targeted + [("durationMs", .number(milliseconds))])
  }
}

extension Property {
  /// The counterexample the last run saved, first: it fails the property again, and is reported
  /// as the failure, or it goes. Whether the property goes on to its tries.
  func savedPasses(_ run: Run, _ body: @escaping (repeat each Value) throws -> Void) async -> Bool {
    guard let saved = run.kept?.saved() else { return true }
    let source = Source.replay(saved.choices)
    let input = draw(source)
    guard case .failed(let bug) = await triedOnce(run, source, { try body(repeat each input) })
    else {
      run.kept?.passedSaved()
      return true
    }
    let seed = Seed(saved.seed)
    let header = "\(run.name) failed on its saved counterexample (seed \(seed))"
    let found = Found(
      choices: source.choices, seed: seed, tries: 0, discarded: 0, fromCorpus: false)
    let written = self.input(drawn(repeat each input), noting: source.choices)
    run.failed(Failure(message: bug.message, header: header, input: written), found: found)
    return false
  }
}
