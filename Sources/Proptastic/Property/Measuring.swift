import Foundation

/// One property's run as `PROPTASTIC_LOG`'s line says it, for a measuring run to read, as Java's
/// and Rust's write it: tab-separated, the property's class and signature, as its manifest line
/// says them; `recording` where failing inputs are added to the corpus, as on a mutant's run, else
/// `-`; how it ended; its tries, and how many of them were corpus entries; where a failing try came
/// from; how long it took in microseconds; and its corpus's key, how many entries it had and how
/// many of them were stale.
struct LogLine: Equatable {
  var `class`: String
  var signature: String
  var recording: Bool
  /// `passed`, `budget` for a pass whose budget ran out first, or `failed`.
  var outcome: String
  /// The tries that passed, or the tries up to the one that failed, that one included.
  var tries: Int
  var fromCorpus: Int
  /// Where the failing try came from, `corpus:<entry>`, `every`, `targeted` or `random`; `-` for
  /// a pass.
  var by: String
  var microseconds: Int
  var key: String
  var entries: Int
  var stale: Int

  /// The line, its fields between tabs, with its line break.
  var text: String {
    let fields: [String] = [
      `class`, signature, recording ? "recording" : "-", outcome, String(tries),
      String(fromCorpus), by, String(microseconds), key, String(entries), String(stale),
    ]
    return fields.joined(separator: "\t") + "\n"
  }
}

/// How a mutant fared against one corpus entry, as mutastic's record says it.
enum Against: String {
  /// The entry failed the property: it caught the mutant.
  case caught
  case passed
  /// An assumption or a filter threw the entry away.
  case discarded
}

extension Kept {
  /// How many of `entries` are stale: found under other domains than these.
  func stale(among entries: [Entry]) -> Int {
    guard let corpus else { return 0 }
    return entries.filter { entry in entry.isStale(under: corpus.fingerprint) }.count
  }

  /// With `PROPTASTIC_CORPUS_REKEY` on, writes each stale entry again under the domains as they
  /// are now where `decodes` says its choices still draw the same input.
  func rekey(where decodes: (Choices) -> Bool) {
    guard settings.corpusRekey, let corpus else { return }
    for entry in corpus.entries() where entry.isStale(under: corpus.fingerprint) {
      if decodes(entry.choices) { try? corpus.rekey(entry) }
    }
  }

  /// The file mutastic's record goes to and the mutant this run tests, where this is a mutant's
  /// run that keeps the record: both are said, and there's a corpus.
  var measures: (file: String, mutant: String)? {
    guard let file = settings.corpusMatrix, let mutant = settings.mutant, corpus != nil else {
      return nil
    }
    return (file, mutant)
  }

  /// Appends to mutastic's record how the mutant fared against each entry, in one write: a line
  /// each, tab-separated, the corpus's key, the entry's hash, the mutant, how it fared, and whether
  /// the entry is `stale` or `fresh`.
  func measured(_ outcomes: [(entry: Entry, against: Against)]) {
    guard let (file, mutant) = measures, let corpus else { return }
    let lines = outcomes.map { outcome in
      let fresh = outcome.entry.isStale(under: corpus.fingerprint) ? "stale" : "fresh"
      let fields = [corpus.key, outcome.entry.hash, mutant, outcome.against.rawValue, fresh]
      return fields.joined(separator: "\t") + "\n"
    }
    Store.append(lines.joined(), to: file)
  }
}

/// How a run ended, as its log line says it: `passed`, `budget` or `failed`, after `tries`, of
/// which `fromCorpus` were corpus entries, the failing one `by` where it came from.
struct Logged: Equatable {
  var outcome: String
  var tries: Int
  var fromCorpus: Int
  var by = "-"
}

extension Sources {
  /// How a run that passed the tries `count` says ended: `budget` where its budget `ranOut`.
  func ended(passing count: Count, ranOut: Bool) -> Logged {
    Logged(
      outcome: ranOut ? "budget" : "passed", tries: count.tried,
      fromCorpus: fromCorpus(after: count))
  }

  /// How a run ended whose try from `source`, after the tries `count` says were made, failed: by
  /// a corpus entry, `corpus:<entry>`, every value, a `target` climb or a random draw.
  func ended(failing source: Source, after count: Count) -> Logged {
    let made = count.tried + count.discarded
    let by =
      made < entries.count
      ? "corpus:" + entries[made].hash
      : every != nil ? "every" : source.afresh ? "random" : "targeted"
    return Logged(
      outcome: "failed", tries: count.tried + 1, fromCorpus: min(entries.count, made + 1), by: by)
  }
}

extension Run {
  /// Appends the run's line to `PROPTASTIC_LOG`'s file, where it names one and the run keeps its
  /// files: how it `ended`, its corpus having had `entries`. A line that can't be written never
  /// fails a test.
  func log(_ ended: Logged, entries: [Entry]) {
    guard let file = settings.log, let kept else { return }
    let took = elapsed().components
    let line = LogLine(
      class: kept.line.class, signature: kept.line.signature, recording: settings.corpusRecord,
      outcome: ended.outcome, tries: ended.tries, fromCorpus: ended.fromCorpus, by: ended.by,
      microseconds: Int(took.seconds) * 1_000_000 + Int(took.attoseconds / 1_000_000_000_000),
      key: kept.line.key, entries: entries.count, stale: kept.stale(among: entries))
    Store.append(line.text, to: file)
  }
}

extension Property {
  /// With `PROPTASTIC_CORPUS_REKEY` on, each stale corpus entry whose choices still decode under
  /// the domains as they are now is written again under them: first, so a property that fails on
  /// an example or a saved counterexample is re-keyed too.
  func rekeyed(_ run: Run) {
    run.kept?.rekey(where: decodes)
  }

  /// Whether `choices` draw as they were found: each choice in order, under the bound it was found
  /// with, none left over, and no filter rejecting the input, nor a domain refusing.
  func decodes(_ choices: Choices) -> Bool {
    let source = Source.replay(choices)
    _ = draw(source)
    let found = source.refusal == nil && source.rejected == nil
    return found && source.choices.choices == choices.choices
  }

  /// On a mutant's run that asks for it, every corpus entry is tried against the mutant, not only
  /// up to the first that fails, and how it fared appended to mutastic's record, which `corpus
  /// --prune` keeps a minimal cover from. The run then goes on as usual.
  func measured(_ run: Run, _ body: @escaping (repeat each Value) throws -> Void) async {
    guard let kept = run.kept, kept.measures != nil else { return }
    let entries = kept.entries()
    guard !entries.isEmpty else { return }
    var outcomes: [(entry: Entry, against: Against)] = []
    for entry in entries {
      let source = Source.replay(entry.choices)
      let input = draw(source)
      let trying = Trying.choices(entry.choices)
      let against: Against =
        switch await triedOnce(run, source, trying, { try body(repeat each input) }) {
        case .passed: .passed
        case .discarded: .discarded
        case .failed: .caught
        }
      outcomes.append((entry, against))
    }
    kept.measured(outcomes)
  }
}
