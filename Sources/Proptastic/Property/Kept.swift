import Foundation
import Testing

/// Where a property's `forAll(…)` is called: its file as `#fileID` and `#filePath` give it, and
/// its line. The manifest's `at` is the first and the line; the second finds the package.
struct Origin: Equatable {
  var fileID: String
  var filePath: String
  var line: Int

  /// `fileID:line`, as a running file says where its property is.
  var at: String { "\(fileID):\(line)" }
}

/// What one property leaves for the CLI and the next run (the `files` binding, E4): its line in
/// the manifest, its event, the counterexample it saved, and its corpus (decisions 29, 52, 58, 61
/// and 67). The settings say which: `PROPTASTIC_EVENTS=false`, as on a mutant's run, writes no
/// event and no manifest line; `PROPTASTIC_REPLAY=false` neither replays nor saves a
/// counterexample; `PROPTASTIC_CORPUS=off` keeps no corpus, and `PROPTASTIC_CORPUS_RECORD` adds
/// each failing input to it. A file that can't be written never fails a test: the failure already
/// says all a person needs, and the files are a tool's convenience.
struct Kept {
  /// Where its files go.
  let place: Place
  /// Its line in the manifest, which names it.
  let line: ManifestProperty
  /// Its corpus; nil when it keeps none.
  let corpus: Corpus?
  let settings: Settings
  /// What every event it writes carries.
  let stamp: Event.Stamp
  /// Where its `forAll(…)` is, `fileID:line`.
  let at: String

  /// The files of `run`'s property, whose `forAll(…)` is at `origin`, whose domains are of
  /// `shape`, and whose own name, if `.id(…)` gave it one, is `own`.
  init(_ run: Run, at origin: Origin, shape: String, own: String? = nil) {
    let (id, suites) = Self.identity(of: run.tested.id)
    // Its corpus's key: `id.` and its own name, which keeps the corpus through a rename or a move,
    // else its id.
    let key = own.map { own in "id." + own } ?? id
    place = Place(of: origin.filePath, under: run.settings)
    line = ManifestProperty(
      id: id, class: suites, method: run.name, signature: run.name, key: key, domains: shape,
      seed: run.seed.description, seeded: run.seeded, tries: run.tries,
      budget: run.settings.budget.map(Budget.said),
      profile: run.settings.profile.rawValue, at: .init(path: origin.fileID, line: origin.line),
      displayName: run.tested.displayName)
    corpus = place.corpus.map { Corpus(root: $0, key: key, shape: shape) }
    settings = run.settings
    stamp = Event.Stamp(
      property: run.tested.property, displayName: run.tested.displayName, started: run.started)
    at = origin.at
  }

  /// The test's own id as Swift Testing writes it, `Module.Outer/Inner/sortKeepsSize()`, with no
  /// source position, and its class, the module and suites: `Module.Outer/Inner`, or the module
  /// alone for a test in no suite. An XCTest method's is `Module.SortTests/testSortKeepsSize`, of
  /// the class `Module.SortTests`.
  static func identity(of test: Tested.Identity) -> (id: String, suites: String) {
    let suites = test.nameComponents.dropLast()
    let id = test.moduleName + "." + test.nameComponents.joined(separator: "/")
    return (
      id, suites.isEmpty ? test.moduleName : test.moduleName + "." + suites.joined(separator: "/")
    )
  }

  /// The counterexamples it saves.
  var counterexamples: Counterexamples { Counterexamples(dir: place.dir, property: line.id) }

  /// Records its line in the manifest, once its pinned examples pass (decision 29).
  func record() {
    if settings.events { try? Manifest.record(line, in: place.dir) }
  }

  /// The counterexample its last run saved, to replay first; none when replay is off, or the file
  /// is refused, which counts as none saved (decision 67).
  func saved() -> Counterexample? {
    settings.replay ? (try? counterexamples.saved()) ?? nil : nil
  }

  /// Saves `choices`, found from `seed`, with `tzdb`, the tz database's version, where they draw a
  /// value in a region's zone, when replay is on; either way their counterexample's id: the saved
  /// file's, kept when its choices are these, else a new one.
  func save(_ choices: Choices, seed: Seed, tzdb: String?) -> String {
    let found = Counterexample(seed: seed.value, choices: choices, tzdb: tzdb)
    let saved = settings.replay ? try? counterexamples.save(found) : nil
    return saved ?? counterexamples.id(of: choices)
  }

  /// Deletes the saved counterexample, which passed.
  func passedSaved() {
    try? counterexamples.delete()
  }

  /// The corpus's entries, in the order they're replayed, once its folder says its property; none
  /// without a corpus.
  func entries() -> [Entry] {
    guard let corpus else { return [] }
    try? corpus.describe()
    return corpus.entries()
  }

  /// Adds a failing input to the corpus, shown as `input`, when each one is recorded.
  func add(_ choices: Choices, input: String) {
    if settings.corpusRecord { _ = try? corpus?.add(choices, input: input) }
  }

  /// Writes its event, `reason` with `fields`, over the last.
  func write(_ reason: String, _ fields: [(String, JSON)]) {
    let event = Event(reason: reason, stamp: stamp, fields: fields)
    if settings.events { try? event.write(in: place.dir, of: line.id) }
  }
}
