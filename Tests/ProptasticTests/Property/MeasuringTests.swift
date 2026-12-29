import Foundation
import Testing

@testable import Proptastic

/// The settings a measuring run and `corpus --prune` set: `PROPTASTIC_LOG`,
/// `PROPTASTIC_CORPUS_MATRIX` with `PROPTASTIC_MUTANT`, and `PROPTASTIC_CORPUS_REKEY`.
@Suite struct MeasuringTests {
  /// What `property` reports, checked in `package` under `environment`.
  func checked(
    _ property: Property<UInt64>, in package: Package, _ environment: [String: String] = [:],
    _ body: @escaping (UInt64) throws -> Void
  ) async -> [String] {
    await reported { reporting in
      await property.check(
        reporting: reporting, keeping: package.origin, launch: Launch(environment: environment),
        body)
    }
  }

  /// The corpus of the running test's property over `Digits`, in `package`, under domains of
  /// `shape`, holding each of `entries`.
  @discardableResult
  func kept(
    _ entries: [String], in package: Package, shape: String = "ProptasticTests.Digits",
    test: String = #function
  ) throws -> Corpus {
    let corpus = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.MeasuringTests/\(test)", shape: shape)
    for text in entries { try corpus.add(try choices(text), input: text) }
    return corpus
  }

  /// The lines `file` holds, split at their tabs, the microseconds checked and taken out.
  func logged(_ file: URL) throws -> [[String]] {
    try #require(contents(file)).split(separator: "\n").map { line in
      var fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
      #expect(fields.count == 11 && Int(fields[7]) != nil, "\(line)")
      fields[7] = "µs"
      return fields
    }
  }

  /// A line the running test's property logs: its class, signature and key its own.
  func logLine(_ fields: [String], test: String = #function) -> [String] {
    let id = "ProptasticTests.MeasuringTests/\(test)"
    return ["ProptasticTests.MeasuringTests", test] + fields.prefix(5) + ["µs", id]
      + fields.suffix(2)
  }

  /// The tries a property from seed 0x5eed made, checked in `package` under `environment`, up to
  /// the first that drew 3 or more, which fails it.
  func failedFrom3(in package: Package, _ environment: [String: String]) async throws -> Int {
    let seen = Seen()
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package, environment) { digit in
      seen.add("\(digit)")
      #expect(digit < 3)
    }
    return try #require(seen.all.firstIndex { digit in Int(digit) ?? 0 >= 3 }) + 1
  }

  @Test func eachRunAppendsItsLineToTheLog() async throws {
    let package = try Package()
    let file = package.root.appendingPathComponent("runs.tsv")
    let logging = ["PROPTASTIC_LOG": file.path]
    #expect(await checked(forAll(Digits()).tries(5), in: package, logging) { _ in }.isEmpty)
    try kept(["7/9", "2/9"], in: package, shape: "other domains")
    try kept(["8/9"], in: package)
    let found = await checked(forAll(Digits()), in: package, logging) { digit in
      #expect(digit != 7)
    }
    #expect(shownIn(found.only) == "7")
    let recorded = [
      "PROPTASTIC_LOG": file.path, "PROPTASTIC_CORPUS": "off", "PROPTASTIC_REPLAY": "false",
      "PROPTASTIC_CORPUS_RECORD": "true",
    ]
    let tries = try await failedFrom3(in: package, recorded)
    let seven = String(Names.entry(try choices("7/9")).dropLast(".txt".count))
    #expect(
      try logged(file) == [
        logLine(["-", "passed", "5", "0", "-", "0", "0"]),
        // The entries run fewer choices first, then smaller: 2, then 7.
        logLine(["-", "failed", "2", "2", "corpus:\(seven)", "3", "2"]),
        logLine(["recording", "failed", "\(tries)", "0", "random", "0", "0"]),
      ])
  }

  @Test func aLineIsItsFieldsBetweenTabs() {
    var line = LogLine(
      class: "Sums.CartTests", signature: "total()", recording: false, outcome: "passed",
      tries: 100, fromCorpus: 2, by: "-", microseconds: 1234, key: "Sums.CartTests/total()",
      entries: 3, stale: 1)
    #expect(
      line.text
        == "Sums.CartTests\ttotal()\t-\tpassed\t100\t2\t-\t1234\tSums.CartTests/total()\t3\t1\n")
    line.recording = true
    #expect(line.text.hasPrefix("Sums.CartTests\ttotal()\trecording\tpassed\t"))
  }

  @Test func aFailingTryIsSaidByWhereItCameFrom() throws {
    let package = try Package()
    try kept(["1/9", "2/9"], in: package)
    let run = try keptRun(Reporting { _ in }, in: package)
    let sources = Sources(run)
    let entries = run.kept?.entries() ?? []
    #expect(entries.count == 2)
    let first = sources.ended(failing: .replay(entries[0].choices), after: Count())
    let byEntry = "corpus:" + entries[0].hash
    #expect(first == Logged(outcome: "failed", tries: 1, fromCorpus: 1, by: byEntry))
    var past = Count()
    past.tried = 1
    past.discards = ["assume": 1]
    let random = sources.ended(failing: .random(1), after: past)
    #expect(random == Logged(outcome: "failed", tries: 2, fromCorpus: 2, by: "random"))
    let targeted = sources.ended(failing: .replay(entries[0].choices), after: past)
    #expect(targeted.by == "targeted")
    let every = Sources(run, every: [try choices("3/9")])
    #expect(every.ended(failing: .replay(try choices("3/9")), after: past).by == "every")
    let budget = Logged(outcome: "budget", tries: 1, fromCorpus: 2)
    #expect(sources.ended(passing: past, ranOut: true) == budget)
    #expect(sources.ended(passing: Count(), ranOut: false).outcome == "passed")
  }

  @Test func aTryThatPassedIsKeptOnlyWhereItsRunAgain() throws {
    var sources = Sources(try keptRun(Reporting { _ in }, in: try Package()))
    var count = Count()
    sources.passed(&count, on: .replay(try choices("1/9")))
    #expect(sources.ran.isEmpty)
    #expect(sources.atRandom.kept.isEmpty)
    sources.passed(&count, on: .random(1))
    // Nothing's followed, so no spec judges the tries.
    #expect(sources.ran.isEmpty)
    #expect(sources.atRandom.kept.count == 1)
    #expect(count.tried == 2)
  }

  @Test func aTryIsKeptForWhatsFollowedOnlyWhereItJudgesLater() throws {
    var run = try keptRun(Reporting { _ in }, in: try Package())
    var count = Count()
    for later in [false, true] {
      run.following = Judging(unmet: nil, later: later)
      var sources = Sources(run)
      sources.passed(&count, on: .random(1))
      #expect(sources.ran.count == (later ? 1 : 0))
    }
    // On threads, as with a model or a spec's graph, each run is judged as it goes.
    #expect(!Searched(on: 2, holding: []).judgesLater)
  }

  @Test func aLogLineSaysHowLongTheRunTookInMicroseconds() throws {
    let package = try Package()
    let file = package.root.appendingPathComponent("runs.tsv")
    var run = try keptRun(Reporting { _ in }, in: package, ["PROPTASTIC_LOG": file.path])
    run.elapsed = { .seconds(2) + .nanoseconds(123_456) }
    run.log(Logged(outcome: "passed", tries: 1, fromCorpus: 0), entries: [])
    let fields = try #require(contents(file)).split(separator: "\t")
    #expect(fields.count == 11)
    #expect(fields[7] == "2000123")
  }

  @Test func aPassWhoseBudgetRanOutIsLoggedSo() async throws {
    let package = try Package()
    let file = package.root.appendingPathComponent("runs.tsv")
    let budgeted = ["PROPTASTIC_LOG": file.path, "PROPTASTIC_BUDGET": "3s"]
    await Stopwatch.$current.withValue(Ticking().stopwatch) {
      _ = await checked(forAll(Digits()).tries(50), in: package, budgeted) { _ in }
    }
    let fields = try #require(try logged(file).only)
    #expect(fields[3] == "budget")
    #expect(Int(fields[4]) ?? 50 < 50)
  }

  @Test func aPropertyThatKeepsNoFilesLogsNothing() async throws {
    let file = scratch().appendingPathComponent("runs.tsv")
    _ = await reported { reporting in
      await forAll(Digits()).tries(3).check(
        reporting: reporting, launch: Launch(environment: ["PROPTASTIC_LOG": file.path])
      ) { _ in }
    }
    #expect(contents(file) == nil)
  }

  @Test func aMutantsRunRecordsWhatEachEntryCaught() async throws {
    let package = try Package()
    let fresh = try kept(["2/9", "7/9"], in: package)
    try kept(["9/9"], in: package, shape: "older domains")
    let record = package.root.appendingPathComponent("matrix.tsv")
    let mutant = ["PROPTASTIC_CORPUS_MATRIX": record.path, "PROPTASTIC_MUTANT": "m1234abcd"]
    let seen = Seen()
    let issues = await checked(forAll(Digits()), in: package, mutant) { digit in
      seen.add("\(digit)")
      #expect(digit != 7)
    }
    #expect(Array(seen.all.prefix(5)) == ["2", "7", "9", "2", "7"])
    #expect(issues.count == 1)
    let line = { (text: String, against: String, stale: String) throws -> String in
      let hash = String(Names.entry(try choices(text)).dropLast(".txt".count))
      return "\(fresh.key)\t\(hash)\tm1234abcd\t\(against)\t\(stale)\n"
    }
    #expect(
      contents(record)
        == (try line("2/9", "passed", "fresh") + line("7/9", "caught", "fresh")
          + line("9/9", "passed", "stale")))
  }

  @Test func aDiscardedEntryIsRecordedAsDiscarded() async throws {
    let package = try Package()
    try kept(["5/9"], in: package)
    let record = package.root.appendingPathComponent("matrix.tsv")
    let mutant = ["PROPTASTIC_CORPUS_MATRIX": record.path, "PROPTASTIC_MUTANT": "m1"]
    let issues = await checked(forAll(Digits()).seed(1).tries(2), in: package, mutant) { digit in
      try assume(digit != 5)
    }
    #expect(issues.isEmpty)
    #expect(contents(record)?.hasSuffix("\tm1\tdiscarded\tfresh\n") == true)
    let passed = try package.event()
    #expect(passed["tries"] as? Int == 2)
    #expect(passed["corpus"] as? Int == 1)
  }

  @Test func aMutantsRecordNeedsItsFileItsMutantAndEntries() async throws {
    let package = try Package()
    let record = package.root.appendingPathComponent("matrix.tsv")
    let both = ["PROPTASTIC_CORPUS_MATRIX": record.path, "PROPTASTIC_MUTANT": "m1"]
    _ = await checked(forAll(Digits()).tries(3), in: package, both) { _ in }
    #expect(contents(record) == nil)
    try kept(["2/9"], in: package)
    _ = await checked(
      forAll(Digits()).tries(3), in: package, ["PROPTASTIC_CORPUS_MATRIX": record.path]
    ) { _ in }
    _ = await checked(forAll(Digits()).tries(3), in: package, ["PROPTASTIC_MUTANT": "m1"]) { _ in }
    var off = both
    off["PROPTASTIC_CORPUS"] = "off"
    _ = await checked(forAll(Digits()).tries(3), in: package, off) { _ in }
    #expect(contents(record) == nil)
    _ = await checked(forAll(Digits()).tries(3), in: package, both) { _ in }
    #expect(contents(record)?.hasSuffix("\tm1\tpassed\tfresh\n") == true)
  }

  @Test func choicesDecodeWhenTheyDrawTheSameAndNothingRejectsThem() throws {
    let notFive = forAll(Digits().filter { digit in digit != 5 })
    #expect(notFive.decodes(try choices("4/9")))
    #expect(!notFive.decodes(try choices("5/9")))
    #expect(!notFive.decodes(try choices("4/8")))
    #expect(!notFive.decodes(try choices("")))
    #expect(!notFive.decodes(try choices("4/9 1/9")))
    #expect(forAll(integers(UInt64.self)).decodes(try choices("7")))
    #expect(!forAll(NoValues()).decodes(try choices("4/9")))
    #expect(!forAll(RejectsEach()).decodes(try choices("4/9")))
  }

  @Test func aStaleEntryThatStillDecodesIsRekeyedWhenAsked() async throws {
    let package = try Package()
    let older = try kept(["4/9", "4/8"], in: package, shape: "older domains")
    let decodes = older.folder.appendingPathComponent(Names.entry(try choices("4/9")))
    let doesnt = older.folder.appendingPathComponent(Names.entry(try choices("4/8")))
    let before = (contents(decodes), contents(doesnt))
    _ = await checked(forAll(Digits()).tries(0), in: package) { _ in }
    #expect((contents(decodes), contents(doesnt)) == before)
    let rekey = ["PROPTASTIC_CORPUS_REKEY": "true", "PROPTASTIC_TRIES": "0"]
    _ = await checked(forAll(Digits()).example(1), in: package, rekey) { digit in
      #expect(digit != 1)
    }
    let fingerprint = Names.fingerprint("ProptasticTests.Digits")
    #expect(
      contents(decodes)
        == "\(Entry.header)\nchoices=4/9\ndomain=\(fingerprint)\ninput=4/9\n")
    #expect(contents(doesnt) == before.1)
  }

  @Test func rekeyingKeepsTheRestOfTheFileAndAddsTheDomainWhereThereWasNone() throws {
    let package = try Package()
    let corpus = try kept([], in: package)
    let file = corpus.folder.appendingPathComponent("a.txt")
    try written("proptastic.corpus/v1\nchoices=1/9\nseen=twice\n", to: file)
    let entry = try #require(corpus.entries().first)
    try corpus.rekey(entry)
    #expect(
      contents(file)
        == "proptastic.corpus/v1\nchoices=1/9\ndomain=\(corpus.fingerprint)\nseen=twice\n")
    try FileManager.default.removeItem(at: file)
    try corpus.rekey(entry)
    #expect(contents(file) == nil)
    let bare = corpus.folder.appendingPathComponent("c.txt")
    try written("proptastic.corpus/v1\ninput=1\n", to: bare)
    try corpus.rekey(Entry(name: "c.txt", choices: entry.choices, domain: "", input: ""))
    #expect(contents(bare) == "proptastic.corpus/v1\ninput=1\ndomain=\(corpus.fingerprint)\n")
    #expect(entry.hash == "a")
    #expect(Entry(name: "b", choices: entry.choices, domain: "", input: "").hash == "b")
  }

  @Test func rekeyingKeepsALastLineWithNoBreakAndSaysWhatItCantWrite() throws {
    let package = try Package()
    let corpus = try kept([], in: package)
    let entry = Entry(name: "d.txt", choices: try choices("1/9"), domain: "", input: "")
    let unended = corpus.folder.appendingPathComponent("d.txt")
    try written("proptastic.corpus/v1\nchoices=1/9", to: unended)
    try corpus.rekey(entry)
    #expect(
      contents(unended) == "proptastic.corpus/v1\nchoices=1/9\ndomain=\(corpus.fingerprint)\n")
    // Its own name fits, but not with the temporary file's around it.
    let long = String(repeating: "a", count: 246) + ".txt"
    let longFile = corpus.folder.appendingPathComponent(long)
    try written("proptastic.corpus/v1\nchoices=1/9\n", to: longFile)
    #expect(throws: FileError.self) {
      try corpus.rekey(Entry(name: long, choices: entry.choices, domain: "", input: ""))
    }
  }

  @Test func eachAppendAddsToTheFileInOneWrite() throws {
    let folder = scratch()
    let file = folder.appendingPathComponent("record.tsv")
    #expect(Store.append("one\n", to: file.path))
    #expect(Store.append("two\n", to: file.path))
    #expect(contents(file) == "one\ntwo\n")
    #expect(!Store.append("three\n", to: folder.appendingPathComponent("gone/record.tsv").path))
  }
}

/// A domain that says it has no values, and draws a digit all the same.
struct NoValues: Domain, Proptastic.Refusing {
  typealias Value = UInt64

  var refusal: String? { "no values" }

  func draw(_ source: Source) -> UInt64 { source.choice(9) }
}

/// A domain that draws a digit and rejects it, as a filter that found none it keeps does.
struct RejectsEach: Domain {
  typealias Value = UInt64

  func draw(_ source: Source) -> UInt64 {
    let digit = source.choice(9)
    source.reject(by: "a filter")
    return digit
  }
}
