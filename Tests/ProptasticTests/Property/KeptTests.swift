import Foundation
import Testing

@testable import Proptastic

/// A package of a test's own, with a `Package.swift`, and the place of a `forAll(…)` in it.
struct Package {
  let root: URL
  let origin: Origin

  init() throws {
    root = scratch()
    try written("// swift-tools-version: 6.2\n", to: root.appendingPathComponent("Package.swift"))
    let file = root.appendingPathComponent("Tests/SumTests/SumTests.swift")
    origin = Origin(fileID: "SumTests/SumTests.swift", filePath: file.path, line: 12)
  }

  /// proptastic's directory in it.
  var dir: URL { root.appendingPathComponent(".build/proptastic") }

  /// The manifest's properties.
  var manifest: [ManifestProperty]? {
    Manifest.properties(contents(dir.appendingPathComponent("properties.json")) ?? "")
  }

  /// The events written, by their files' names.
  var events: [String] {
    let folder = dir.appendingPathComponent("events")
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return names.sorted().compactMap { contents(folder.appendingPathComponent($0)) }
  }

  /// The only event written, as JSON.
  func event() throws -> [String: Any] {
    let line = try #require(events.only)
    return try #require(try JSON.read(Data(line.utf8)) as? [String: Any])
  }

  /// The counterexamples saved, by their files' names.
  var saved: [String] {
    Store.texts(in: dir.appendingPathComponent("counterexamples")).compactMap(contents)
  }

  /// The entries in the corpus's folders.
  var entries: [URL] {
    let corpus = root.appendingPathComponent(".proptastic/corpus")
    let folders = (try? FileManager.default.contentsOfDirectory(atPath: corpus.path)) ?? []
    return folders.flatMap { Store.texts(in: corpus.appendingPathComponent($0)) }
      .filter { $0.lastPathComponent != "property.txt" }
  }
}

/// The counterexample a report shows.
func shownIn(_ report: String?) -> String {
  String(report?.split(separator: "counterexample: ").last?.prefix { $0 != "\n" } ?? "")
}

@Suite struct KeptTests {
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

  @Test func aPassingPropertyRecordsItsLineAndItsEvent() async throws {
    let package = try Package()
    let issues = await checked(forAll(Digits()).seed(0x5eed).tries(20), in: package) { _ in }
    #expect(issues.isEmpty)
    let id = "ProptasticTests.KeptTests/aPassingPropertyRecordsItsLineAndItsEvent()"
    let line = ManifestProperty(
      id: id, class: "ProptasticTests.KeptTests",
      method: "aPassingPropertyRecordsItsLineAndItsEvent()",
      signature: "aPassingPropertyRecordsItsLineAndItsEvent()", key: id,
      domains: "ProptasticTests.Digits", seed: "0x5eed", seeded: "chain", tries: 20, budget: nil,
      profile: "local", at: .init(path: "SumTests/SumTests.swift", line: 12))
    #expect(package.manifest == [line])
    let event = try package.event()
    #expect(event["reason"] as? String == "property-passed")
    let property = "KeptTests/aPassingPropertyRecordsItsLineAndItsEvent()"
    #expect(event["property"] as? String == property)
    #expect(event["tries"] as? Int == 20)
    #expect(event["seed"] as? String == "0x5eed")
    #expect(event["corpus"] as? Int == 0)
    #expect(package.saved.isEmpty)
    #expect(
      FileManager.default.fileExists(
        atPath: Event.file(in: package.dir, of: id).path))
  }

  @Test func aFailureSavesItsCounterexampleWhichTheNextRunReplaysFirst() async throws {
    let package = try Package()
    let first = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in
      #expect(digit < 5)
    }
    let digit = shownIn(first.only)
    let saved = try #require(package.saved.only)
    let failed = try package.event()
    #expect(failed["reason"] as? String == "property-failed")
    let id = try #require(failed["id"] as? String)
    #expect(saved == "id=\(id)\nseed=24301\nchoices=\(digit)/9\n")
    let again = await checked(forAll(Digits()).seed(1), in: package) { digit in #expect(digit < 5) }
    #expect(
      try #require(again.only).hasSuffix(
        "aFailureSavesItsCounterexampleWhichTheNextRunReplaysFirst() failed on its saved "
          + "counterexample (seed 0x5eed)\n  counterexample: \(digit)\n"
          + "          pin it: .example(\(digit) as UInt64)\n"
          + "          replay: PROPTASTIC_REPLAY=\(failed["token"] as? String ?? "")"))
    let replayed = try package.event()
    #expect(replayed["id"] as? String == failed["id"] as? String)
    #expect(replayed["tries"] as? Int == 0)
    #expect(package.saved == [saved])
  }

  @Test func aFailuresEventSaysWhatItsReportSays() async throws {
    let package = try Package()
    let expectLine = #line + 2
    let first = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in
      #expect(digit < 5)
    }
    let digit = shownIn(first.only)
    let failed = try package.event()
    let tries = try #require(failed["tries"] as? Int)
    #expect(failed["fromCorpus"] as? Bool == false)
    #expect(failed["seed"] as? String == "0x5eed")
    #expect(failed["assertion"] as? String == "Expectation failed: (digit → \(digit)) < 5")
    #expect(
      failed["rendered"] as? String == """
        aFailuresEventSaysWhatItsReportSays() failed after \
        \(counted(tries, "try", "tries")) (seed 0x5eed)
          shrunk counterexample: \(digit)
                         pin it: .example(\(digit) as UInt64)
        """)
    #expect(failed["pin"] as? String == ".example(\(digit) as UInt64)")
    let location = try #require(failed["location"] as? [String: Any])
    #expect(location["path"] as? String == #fileID)
    #expect(location["line"] as? Int == expectLine)
  }

  @Test func aThrownErrorsPlaceIsntKnown() async throws {
    struct Broken: Error {}
    let package = try Package()
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package) { _ in throw Broken() }
    #expect(try package.event()["location"] is NSNull)
  }

  @Test func aSavedCounterexampleThatPassesGoes() async throws {
    let package = try Package()
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in #expect(digit < 5) }
    #expect(package.saved.count == 1)
    let issues = await checked(forAll(Digits()).tries(3), in: package) { _ in }
    #expect(issues.isEmpty)
    #expect(package.saved.isEmpty)
    #expect(try package.event()["reason"] as? String == "property-passed")
  }

  @Test func aFailingExampleWritesItsEventAndNoLine() async throws {
    let package = try Package()
    _ = await checked(forAll(Digits()).example(9), in: package) { digit in #expect(digit < 5) }
    #expect(package.manifest == nil)
    #expect(package.saved.isEmpty)
    let event = try package.event()
    #expect(event["example"] as? Int == 1)
    #expect(event["id"] == nil)
    #expect(event["pin"] == nil)
    let counterexample = try #require(event["counterexample"] as? [String: Any])
    #expect(counterexample["text"] as? String == "9")
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.first?["text"] as? String == "9")
  }

  @Test func aMutantsRunWritesNoEventAndNoLine() async throws {
    let package = try Package()
    let off = ["PROPTASTIC_EVENTS": "false"]
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package, off) { digit in
      #expect(digit < 5)
    }
    #expect(package.manifest == nil)
    #expect(package.events.isEmpty)
    #expect(package.saved.count == 1)
  }

  @Test func withReplayOffNothingIsSavedOrReplayed() async throws {
    let package = try Package()
    let off = ["PROPTASTIC_REPLAY": "false"]
    let first = await checked(forAll(Digits()).seed(0x5eed), in: package, off) { digit in
      #expect(digit < 5)
    }
    #expect(package.saved.isEmpty)
    let property = try #require(package.manifest?.first?.id)
    let id = Names.counterexampleID(of: property, "\(shownIn(first.only))/9")
    #expect(try package.event()["id"] as? String == id)
    let file = Counterexample.file(in: package.dir, of: property)
    try written("id=c00000000\nseed=1\nchoices=9/9\n", to: file)
    // No tries and no corpus: only a replayed counterexample would run.
    let tried = Seen()
    let issues = await checked(forAll(Digits()).tries(0), in: package, off) { digit in
      tried.add("\(digit)")
    }
    #expect(issues.isEmpty)
    #expect(tried.all.isEmpty)
  }

  @Test func aRecordedFailureJoinsTheCorpusWhichRunsFirst() async throws {
    let package = try Package()
    let recording = ["PROPTASTIC_CORPUS_RECORD": "true", "PROPTASTIC_REPLAY": "false"]
    let first = await checked(forAll(Digits()).seed(0x5eed), in: package, recording) { digit in
      #expect(digit < 5)
    }
    let entry = try #require(package.entries.only)
    let digit = shownIn(first.only)
    #expect(contents(entry)?.contains("choices=\(digit)/9\n") == true)
    #expect(contents(entry)?.hasSuffix("input=\(digit)\n") == true)
    let tried = Seen()
    let issues = await checked(forAll(Digits()).seed(1).tries(1), in: package, recording) { digit in
      tried.add("\(digit)")
      #expect(digit < 5)
    }
    // The entry is the first try, and fails: what runs after it is its shrinking.
    #expect(tried.all.first == digit)
    #expect(try #require(issues.only).contains("failed after 1 try (seed 0x1)"))
    #expect(try package.event()["fromCorpus"] as? Bool == true)
  }

  @Test func theCorpusRunsAmongTheTriesOrAloneWithNone() async throws {
    let package = try Package()
    let kept = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.KeptTests/theCorpusRunsAmongTheTriesOrAloneWithNone()",
      shape: "ProptasticTests.Digits")
    for text in ["1/9", "2/9", "3/9"] { try kept.add(try choices(text), input: text) }
    let tried = Seen()
    _ = await checked(forAll(Digits()).tries(2), in: package) { digit in tried.add("\(digit)") }
    #expect(tried.all == ["1", "2"])
    #expect(try package.event()["corpus"] as? Int == 2)
    let alone = Seen()
    _ = await checked(forAll(Digits()).tries(0), in: package) { digit in alone.add("\(digit)") }
    #expect(alone.all == ["1", "2", "3"])
    let described = kept.folder.appendingPathComponent("property.txt")
    #expect(contents(described)?.hasSuffix("shape=ProptasticTests.Digits\n") == true)
    let discarded = Seen()
    _ = await checked(forAll(Digits()).tries(3), in: package) { digit in
      try assume(digit != 1)
      discarded.add("\(digit)")
    }
    #expect(Array(discarded.all.prefix(2)) == ["2", "3"])
    #expect(try package.event()["corpus"] as? Int == 3)
  }

  @Test func aFailureJustPastTheCorpusIsntFromIt() async throws {
    let package = try Package()
    let kept = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.KeptTests/aFailureJustPastTheCorpusIsntFromIt()",
      shape: "ProptasticTests.Digits")
    try kept.add(try choices("1/9"), input: "1")
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in #expect(digit == 1) }
    let failed = try package.event()
    #expect(failed["tries"] as? Int == 2)
    #expect(failed["fromCorpus"] as? Bool == false)
    let discarding = try Package()
    let entry = Corpus(
      root: discarding.root.appendingPathComponent(".proptastic/corpus"), key: kept.key,
      shape: kept.shape)
    try entry.add(try choices("1/9"), input: "1")
    _ = await checked(forAll(Digits()).seed(0x5eed), in: discarding) { digit in
      try assume(digit != 1)
      #expect(digit == 1)
    }
    let past = try discarding.event()
    #expect(past["fromCorpus"] as? Bool == false)
    #expect((past["discarded"] as? Int ?? 0) >= 1)
  }

  @Test func aSavedCounterexampleThatThrowsFailsAgain() async throws {
    struct Broken: Error {}
    let package = try Package()
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in #expect(digit < 5) }
    let again = await checked(forAll(Digits()).seed(1), in: package) { _ in throw Broken() }
    #expect(try #require(again.only).contains("failed on its saved counterexample (seed 0x5eed)"))
  }

  @Test func anAgentReadsThatTheSavedCounterexampleFailedAgain() async throws {
    let package = try Package()
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package) { digit in #expect(digit < 5) }
    let again = await reportedUnderSwiftPM(
      forAll(Digits()).seed(1), ["PROPTASTIC_AGENT": "true"], in: package
    ) { digit in #expect(digit < 5) }
    #expect(
      try #require(again.only).hasPrefix(
        "proptastic: FAIL · a property failed on its saved counterexample · seed 0x5eed\n"))
  }

  @Test func aRunCountsTheMillisecondsSinceItStarted() throws {
    var run = try #require(
      Run.starting(Run.Asked(), in: .current, launch: [:], reporting: Reporting { _ in }))
    run.started = Date(timeIntervalSinceNow: -2)
    #expect((2000..<60_000).contains(run.milliseconds))
  }

  @Test func withTheCorpusOffNoneIsKept() async throws {
    let package = try Package()
    let off = ["PROPTASTIC_CORPUS": "OFF", "PROPTASTIC_CORPUS_RECORD": "true"]
    _ = await checked(forAll(Digits()).seed(0x5eed), in: package, off) { digit in #expect(digit < 5)
    }
    #expect(
      !FileManager.default.fileExists(
        atPath: package.root.appendingPathComponent(".proptastic").path))
  }

  @Test func theTestsIDLeavesOutItsPlace() throws {
    var test = Tested.Identity(try #require(Test.current).id)
    #expect(Kept.identity(of: test).id == "ProptasticTests.KeptTests/theTestsIDLeavesOutItsPlace()")
    #expect(Kept.identity(of: test).suites == "ProptasticTests.KeptTests")
    test.nameComponents = ["Outer", "Inner", "nested()"]
    #expect(Kept.identity(of: test).id == "ProptasticTests.Outer/Inner/nested()")
    #expect(Kept.identity(of: test).suites == "ProptasticTests.Outer/Inner")
    test.nameComponents = ["free()"]
    #expect(Kept.identity(of: test).id == "ProptasticTests.free()")
    #expect(Kept.identity(of: test).suites == "ProptasticTests")
  }

  @Test func forAllKnowsWhereItIsAndWhatItDraws() {
    let one = forAll(Digits())
    #expect(one.origin.line == #line - 1)
    #expect(one.origin.fileID == #fileID)
    #expect(one.origin.filePath == #filePath)
    #expect(one.shape == "ProptasticTests.Digits")
    let two = forAll(Digits(), booleans())
    #expect(two.origin.line == #line - 1)
    #expect(two.origin.filePath == #filePath)
    #expect(two.shape == "ProptasticTests.Digits, Proptastic.Booleans")
  }
}

@Suite struct PlaceTests {
  @Test func theFilesGoInThePackageFoundAboveTheSource() throws {
    let package = try Package()
    let place = Place(of: package.origin.filePath, under: Settings())
    #expect(place.dir.path == package.root.appendingPathComponent(".build/proptastic").path)
    #expect(place.corpus?.path == package.root.appendingPathComponent(".proptastic/corpus").path)
    #expect(
      Place.package(above: URL(fileURLWithPath: package.origin.filePath))?.path == package.root.path
    )
  }

  @Test func aSettingsPathIsTakenFromThePackagesRoot() throws {
    let package = try Package()
    var settings = Settings()
    settings.dir = "out/props"
    settings.corpus = "/elsewhere/corpus"
    let place = Place(of: package.origin.filePath, under: settings)
    #expect(place.dir.path == package.root.appendingPathComponent("out/props").path)
    #expect(place.corpus?.path == "/elsewhere/corpus")
    settings.corpus = "off"
    #expect(Place(of: package.origin.filePath, under: settings).corpus == nil)
  }

  @Test func withNoPackageTheFilesGoInTheTemporaryFolder() {
    let source = scratch().appendingPathComponent("Loose.swift").path
    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("proptastic")
    #expect(Place.package(above: URL(fileURLWithPath: source)) == nil)
    #expect(
      Place(of: source, under: Settings()).dir.path
        == temporary.appendingPathComponent(".build/proptastic").path)
  }

  @Test func runsSayWhereTheirSeedCameFrom() throws {
    let start = { (asked: Run.Asked, environment: [String: String]) in
      Run.starting(
        asked, in: .current, launch: Launch(environment: environment), reporting: Reporting { _ in }
      )
    }
    #expect(
      try #require(start(Run.Asked(seed: Seed(1)), ["PROPTASTIC_SEED": "0x2"])).seeded == "chain")
    #expect(try #require(start(Run.Asked(), ["PROPTASTIC_SEED": "0x2"])).seeded == "setting")
    #expect(try #require(start(Run.Asked(), [:])).seeded == "random")
    #expect(
      try #require(start(Run.Asked(), ["PROPTASTIC_EVENTS": "false"])).settings.events == false)
  }
}
