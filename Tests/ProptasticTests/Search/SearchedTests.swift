import Foundation
import Testing

@testable import Proptastic

/// Answers kept for a test to read, and a stop it sets.
final class Said: Search.Answers, @unchecked Sendable {
  private(set) var lines: [String] = []
  var stopping = false

  func say(_ fields: [String]) {
    lines.append(fields.joined(separator: "\t"))
  }

  /// Each line's first field.
  var words: [String] { lines.map { String($0.prefix { $0 != "\t" }) } }
}

/// The id of the property the running test checks, as the manifest has it.
func runningID() throws -> String {
  Kept.identity(of: Tested.Identity(try #require(Test.current).id)).id
}

@Suite struct SearchedTests {
  let probes = FakeProbes()
  let said = Said()
  let package: Package

  init() throws {
    package = try Package()
  }

  /// Wiring that reads `probes`, answers to `said`, and searches every time.
  var wiring: Search.Wiring {
    let (probes, said) = (probes, said)
    return Search.Wiring(probes: { _ in probes }, answers: { said }, first: { true })
  }

  /// What a property of lists of bytes reports, checking `body` in the package, armed for the
  /// running test's property with `environment` besides.
  func checked(
    _ environment: [String: String] = [:], armed: Bool = true,
    _ body: @escaping ([UInt8]) throws -> Void
  ) async throws -> [String] {
    var variables = environment
    if armed { variables["PROPTASTIC_FUZZ"] = try runningID() }
    let launch = Launch(environment: variables)
    let property = forAll(lists(integers(UInt8.self))).seed(0x5eed)
    return await Search.Wiring.$current.withValue(wiring) {
      await reported { reporting in
        await property.check(reporting: reporting, keeping: package.origin, launch: launch, body)
      }
    }
  }

  /// The fuzz-only area of the running test's property.
  func area() throws -> FuzzArea {
    FuzzArea(root: package.root.appendingPathComponent(FuzzArea.path), id: try runningID())
  }

  @Test func anArmedPropertySearchesInPlaceOfItsTriesAndClaimsNoPass() async throws {
    let environment = ["PROPTASTIC_TRIES": "300", "PROPTASTIC_FUZZ_SEED": "0x7"]
    let issues = try await checked(environment) { bytes in probes.hit(min(bytes.count, 63)) }
    #expect(issues.isEmpty)
    #expect(said.words.first == "STARTED" && said.words.last == "SEARCHED")
    #expect(said.lines.first == "STARTED\t\(try runningID())\t60")
    let searched = try #require(said.lines.last?.split(separator: "\t").map(String.init))
    #expect(searched.count == 6 && searched[1] == "300" && searched[2] == "300")
    #expect(searched[5] == "60")
    // No pass is claimed: the manifest has its line, but no event says it passed.
    #expect(package.manifest?.count == 1)
    #expect(package.events.isEmpty)
    #expect(try area().inputs().count == Int(searched[3]))
  }

  @Test func eachTryOfASearchIsWrittenBeforeItRunsWithTheSearchsSeedAndItsNumber() async throws {
    let kept = try #require(try keptRun(Reporting { _ in }, in: package).kept)
    let seen = Seen()
    let drawn = Seen()
    let environment = ["PROPTASTIC_TRIES": "3", "PROPTASTIC_FUZZ_SEED": "0x7"]
    _ = try await checked(environment) { bytes in
      seen.add(contents(kept.running) ?? "none")
      drawn.add("\(bytes)")
    }
    #expect(seen.all.count == 3)
    for (index, text) in seen.all.enumerated() {
      let running = try #require(Running(parsing: text))
      guard case .searched(let seed, let number, let choices) = running.trying else {
        Issue.record("not a searched try: \(text)")
        continue
      }
      #expect(seed == Seed(0x7) && number == index + 1)
      let replayed = Source.replay(choices).draw(lists(integers(UInt8.self)))
      #expect("\(replayed)" == drawn.all[index])
    }
  }

  /// An armed search is watched with the limit `fuzz` gives and proptastic's directory, and
  /// neither its shrinking nor what comes after is timed.
  @Test func anArmedSearchsInputsAreWatchedUntilItEnds() async throws {
    let watched = Search.Watched()
    let given = Seen()
    var wiring = wiring
    wiring.watched = { dir, limit in
      given.add("\(dir.lastPathComponent) \(limit)")
      return watched
    }
    let timed = Seen()
    let launch = Launch(environment: [
      "PROPTASTIC_FUZZ": try runningID(), "PROPTASTIC_TRIES": "50",
      "PROPTASTIC_FUZZ_INPUT_LIMIT": "250",
    ])
    _ = await Search.Wiring.$current.withValue(wiring) {
      await reported { reporting in
        let body = { @Sendable (_: UInt8) in
          timed.add(watched.overdue(.zero) == nil ? "no" : "yes")
          if timed.all.count >= 5 { throw Planted(description: "the fifth on") }
        }
        await forAll(integers(UInt8.self)).check(
          reporting: reporting, keeping: package.origin, launch: launch, body)
      }
    }
    #expect(given.all == ["proptastic \(Duration.milliseconds(250))"])
    #expect(timed.all.prefix(5).allSatisfy { $0 == "yes" })
    #expect(timed.all.count > 5 && timed.all.dropFirst(5).allSatisfy { $0 == "no" })
  }

  @Test func aFailureASearchFindsIsShrunkSavedAndCountedAsASearch() async throws {
    let issues = try await checked(["PROPTASTIC_TRIES": "20000"]) { bytes in
      try readHeader(bytes, probes)
    }
    let report = try #require(issues.only)
    #expect(report.contains("failed after "))
    #expect(report.contains(" tries of a search (seed 0x"))
    #expect(report.contains("shrunk counterexample: [0xCA, 0xFE, 0xBA, 0xBE] as [UInt8]"))
    #expect(said.words.first == "STARTED" && said.words.suffix(2) == ["PROGRESS", "FOUND"])
    let saved = try #require(package.saved.only)
    let id = try #require(saved.lines.first { $0.hasPrefix("id=") }?.dropFirst(3))
    let progress = said.lines[said.lines.count - 2]
    let tries = try #require(progress.split(separator: "\t").dropFirst().first)
    #expect(said.lines.last == "FOUND\t\(id)\t\(tries)")
    #expect(try package.event()["reason"] as? String == "property-failed")
  }

  /// The nightly loop on a fresh machine, which has the corpus and no saved counterexample
  /// (decision 199): a find is new once, then known until it's fixed, when it's searched past.
  @Test func aSearchSaysWhenItsFailureWasInTheCorpus() async throws {
    let environment = [
      "PROPTASTIC_TRIES": "20000", "PROPTASTIC_CORPUS_RECORD": "true", "PROPTASTIC_REPLAY": "false",
    ]
    _ = try await checked(environment) { bytes in try readHeader(bytes, probes) }
    #expect(try package.event()["fromCorpus"] as? Bool == false)
    #expect(package.entries.count == 1)
    _ = try await checked(environment) { bytes in try readHeader(bytes, probes) }
    #expect(try package.event()["fromCorpus"] as? Bool == true)
    #expect(package.entries.count == 1)
    let few = environment.merging(["PROPTASTIC_TRIES": "30"]) { $1 }
    let fixed = try await checked(few) { bytes in probes.hit(min(bytes.count, 63)) }
    #expect(fixed.isEmpty && said.words.last == "SEARCHED")
    #expect(package.entries.count == 1)
  }

  @Test func anEntryIsKnownByItsPlaceInTheSearchOrByItsChoices() {
    let entries = [7, 8].map { digit in
      Entry(name: "\(digit)", choices: Choices(under(9, [digit])), domain: "", input: "\(digit)")
    }
    let other = Choices(under(9, [5]))
    let known = (1...6).map { entries.held(other, on: $0, after: 2) }
    #expect(known == [false, false, true, true, false, false])
    #expect(entries.held(Choices(under(9, [8])), on: 1, after: 2))
    #expect(!([Entry]()).held(other, on: 3, after: 2))
  }

  @Test func aFoundCounterexampleNotSavedIsSaidAsADash() async throws {
    let environment = ["PROPTASTIC_TRIES": "20000", "PROPTASTIC_REPLAY": "false"]
    _ = try await checked(environment) { bytes in try readHeader(bytes, probes) }
    #expect(said.lines.last?.hasPrefix("FOUND\t-\t") == true)
  }

  @Test func aPropertyThatFailsBeforeItsSearchSaysSo() async throws {
    let property = forAll(integers(UInt8.self)).example(7)
    let launch = Launch(environment: ["PROPTASTIC_FUZZ": try runningID()])
    let issues = await Search.Wiring.$current.withValue(wiring) {
      await reported { reporting in
        let origin = package.origin
        await property.check(reporting: reporting, keeping: origin, launch: launch) { byte in
          if byte == 7 { throw Planted(description: "seven") }
        }
      }
    }
    let first = try #require(issues.only?.lines.first)
    #expect(said.words == ["STARTED", "ERROR"])
    let name = "aPropertyThatFailsBeforeItsSearchSaysSo()"
    #expect(said.lines.last == "ERROR\t\(name) failed before its search: \(first)")
  }

  @Test func aBinaryWithoutCoverageSaysSoAndRunsItsTriesAsARound() async throws {
    let wiring = Search.Wiring(
      probes: { _ in FakeProbes(counters: 0, loaded: 0) }, answers: { [said] in said },
      first: { true })
    let launch = Launch(environment: ["PROPTASTIC_FUZZ": try runningID()])
    let issues = await Search.Wiring.$current.withValue(wiring) {
      await reported { reporting in
        await forAll(integers(UInt8.self)).tries(5).check(
          reporting: reporting, keeping: package.origin, launch: launch
        ) { _ in }
      }
    }
    #expect(issues.isEmpty)
    #expect(said.lines == ["NOT-READY\t\(Search.noCounters)"])
    #expect(try package.event()["reason"] as? String == "property-passed")
  }

  @Test func aSearchArmedForAnotherPropertyLeavesThisOneAsItWas() async throws {
    let issues = try await checked(["PROPTASTIC_FUZZ": "Tests.Other/one()"], armed: false) { _ in }
    #expect(issues.isEmpty && said.lines.isEmpty)
    #expect(try package.event()["reason"] as? String == "property-passed")
  }

  @Test func onlyTheFirstSearchOfAProcessIsTaken() async throws {
    let once = Search.Wiring(probes: wiring.probes, answers: wiring.answers, first: { false })
    let launch = Launch(environment: ["PROPTASTIC_FUZZ": try runningID()])
    let issues = await Search.Wiring.$current.withValue(once) {
      await reported { reporting in
        await forAll(integers(UInt8.self)).tries(5).check(
          reporting: reporting, keeping: package.origin, launch: launch
        ) { _ in }
      }
    }
    #expect(issues.isEmpty && said.lines.isEmpty)
  }

  @Test func theNextSearchStartsFromWhatTheLastKeptAndTheCorpus() async throws {
    try area().write(
      .init(kept: [try choices("1/1 9/255 0/1")], reached: [1], found: false), cap: 9)
    let corpus = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"), key: try runningID(),
      shape: "Proptastic.Lists<Proptastic.Integers<Swift.UInt8>>")
    try corpus.add(try choices("1/1 8/255 0/1"), input: "[8]")
    var seen: [[UInt8]] = []
    _ = try await checked(["PROPTASTIC_TRIES": "2", "PROPTASTIC_FUZZ_KEEP": "0"]) { bytes in
      seen.append(bytes)
    }
    #expect(seen == [[9], [8]])
    #expect(try area().inputs().map(\.text) == ["1/1 9/255 0/1"])
  }

  @Test func aSearchThatFoundOneKeepsWhatWasThereBeforeItsOwn() async throws {
    try area().write(
      .init(kept: [try choices("1/1 9/255 0/1")], reached: [1], found: false), cap: 9)
    let corpus = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"), key: try runningID(),
      shape: "")
    try corpus.add(try choices("1/1 3/255 0/1"), input: "[3]")
    try corpus.add(try choices("1/1 5/255 0/1"), input: "[5]")
    // [9] reaches nothing, [3] is kept, and [5] fails.
    let issues = try await checked(["PROPTASTIC_FUZZ_KEEP": "1"]) { bytes in
      if bytes != [9] { probes.hit(0) }
      if bytes == [5] { throw Planted(description: "five") }
    }
    #expect(issues.count == 1)
    #expect(try area().inputs().map(\.text) == ["1/1 9/255 0/1"])
  }

  @Test func aSearchToItsEndKeepsItsOwnBeforeWhatWasThere() async throws {
    try area().write(
      .init(kept: [try choices("1/1 9/255 0/1")], reached: [1], found: false), cap: 9)
    let corpus = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"), key: try runningID(),
      shape: "")
    try corpus.add(try choices("1/1 3/255 0/1"), input: "[3]")
    // [9] reaches nothing, and [3] is kept.
    let environment = ["PROPTASTIC_FUZZ_KEEP": "1", "PROPTASTIC_TRIES": "2"]
    let issues = try await checked(environment) { bytes in
      if bytes != [9] { probes.hit(0) }
    }
    #expect(issues.isEmpty)
    #expect(try area().inputs().map(\.text) == ["1/1 3/255 0/1"])
  }

  /// Seeded, so a run can't draw 50 inputs whose coin skips the refused draw.
  @Test func anInputWhoseDrawIsRefusedIsDiscarded() async throws {
    let launch = Launch(environment: [
      "PROPTASTIC_FUZZ": try runningID(), "PROPTASTIC_TRIES": "50", "PROPTASTIC_FUZZ_SEED": "0x7",
    ])
    let issues = await Search.Wiring.$current.withValue(wiring) {
      await reported { reporting in
        let property = forAll(
          domain { source in source.flag(0.5) ? source.draw(doubles().atLeast(5).atMost(1)) : 0 })
        await property.check(reporting: reporting, keeping: package.origin, launch: launch) { _ in
          probes.hit(0)
        }
      }
    }
    #expect(issues.isEmpty)
    let searched = try #require(said.lines.last?.split(separator: "\t").map(String.init))
    #expect(searched[0] == "SEARCHED" && searched[1] == "50")
    #expect(try #require(Int(searched[2])) < 50)
  }

  @Test func anArmingThatCantBeReadIsRefused() async throws {
    let issues = try await checked(["PROPTASTIC_FUZZ_SEED": "soon"]) { _ in }
    #expect(issues == [Seed.refusal(of: "soon", where: "PROPTASTIC_FUZZ_SEED")])
    #expect(said.lines.isEmpty)
  }

  @Test func aPropertyThatKeepsNoFilesNeverSearches() async throws {
    let launch = Launch(environment: ["PROPTASTIC_FUZZ": try runningID()])
    let issues = await Search.Wiring.$current.withValue(wiring) {
      await reported { reporting in
        let property = forAll(integers(UInt8.self)).tries(5)
        await property.check(reporting: reporting, launch: launch) { _ in }
      }
    }
    #expect(issues.isEmpty && said.lines.isEmpty)
  }
}
