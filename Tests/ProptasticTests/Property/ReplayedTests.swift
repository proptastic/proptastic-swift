import Foundation
import Testing

@testable import Proptastic

/// An order whose type has no source form, so nothing can pin one.
private final class Purchase: CustomStringConvertible, Sendable {
  let held: Int
  let open: Bool

  init(_ held: Int, open: Bool) {
    self.held = held
    self.open = open
  }

  var description: String { "\(held) \(open ? "open" : "shut")" }

  /// A shut order of at least 1,000, which shrinks to 1,000.
  var large: Bool { held >= 1_000 && !open }
}

/// Orders of up to `most`.
private func orders(upTo most: Int = 5_000) -> some Domain<Purchase> {
  domain(integers(Int.self).atLeast(0).atMost(most), booleans()) { held, open in
    Purchase(held, open: open)
  }
}

/// Dates and times in regions' zones and at fixed offsets.
private var zonedTimes: InZones<Zones> { dateTimes().inZones(zones()) }

/// A run given a replay token (decision 226): when a failure prints one, and the one input it runs.
@Suite struct ReplayedTests {
  let package: Package
  /// The exact id of the running test's property.
  let id: String

  init() throws {
    package = try Package()
    id = try runningID()
  }

  /// The running test's name, as a failure says it.
  var name: String { id.split(separator: "/").last.map(String.init) ?? "" }

  /// What `property` reported and told, checked in the package under `environment` as the CLI runs
  /// it.
  private func ran<Value>(
    _ property: Property<Value>, _ environment: [String: String] = [:],
    following: (any Floor)? = nil, _ body: @escaping (Value) throws -> Void
  ) async -> (said: String?, told: [String]) {
    let told = Seen()
    var settings = environment
    settings["PROPTASTIC_COMMANDS"] = "proptastic"
    let said = await reported { reporting in
      var telling = reporting
      telling.tell = { line in told.add(line) }
      await property.check(
        reporting: telling, keeping: package.origin, launch: Launch(environment: settings),
        following: following, body)
    }
    return (said.only, told.all)
  }

  /// What a property that fails on a large order reports under `environment`, an open one pinned.
  private func failingOnLarge(_ environment: [String: String] = [:]) async throws -> String {
    let seeded = ["PROPTASTIC_SEED": "0x5eed"].merging(environment) { _, given in given }
    let property = forAll(orders()).example(Purchase(0, open: true))
    return try #require(await ran(property, seeded) { order in #expect(!order.large) }.said)
  }

  /// The token in the last event.
  private func token() throws -> String {
    try #require(try package.event()["token"] as? String)
  }

  /// The line the CLI replays `token` with.
  private func line(_ token: String) -> String {
    "replay: proptastic run --only='\(id)' --replay=\(token)"
  }

  /// What a token that doesn't fit the running test is refused with.
  private func misfit(_ token: String) -> String {
    "proptastic: the replay token \(token.prefix(12))_… doesn't fit \(name): it's from another "
      + "test, or this one's domains have changed since"
  }

  @Test func anInputWithNoSourceFormHasAReplayLineBeforeItsRerun() async throws {
    let report = try await failingOnLarge()
    let choices = Choices([Choice(value: 1_000, bound: 5_000), Choice(value: 0, bound: 1)])
    let token = try token()
    #expect(token == Token(of: id, choices, tzdb: nil)?.description)
    #expect(
      report.hasSuffix(
        """
          shrunk counterexample: 1000 shut
                         pin it: .seed(0x5eed)  // no source form for this input
                         \(line(token))
                          rerun: proptastic run --only='\(id)' --seed=0x5eed
        """))
  }

  @Test func anInputAPinHoldsHasItsTokenInTheEventUntilItsASavedOne() async throws {
    let digits = forAll(Digits()).seed(0x5eed)
    let first = try #require(await ran(digits) { digit in #expect(digit < 3) }.said)
    #expect(!first.contains("replay:"))
    #expect(try token().hasSuffix("_3"))
    let saved = try #require(await ran(digits) { digit in #expect(digit < 3) }.said)
    #expect(saved.contains(" failed on its saved counterexample "))
    #expect(saved.hasSuffix("\n          \(line(try token()))"))
  }

  @Test func aCorpusEntrysFailureHasAReplayLine() async throws {
    let recording = ["PROPTASTIC_CORPUS_RECORD": "true", "PROPTASTIC_REPLAY": "false"]
    let digits = forAll(Digits()).seed(0x5eed)
    _ = await ran(digits, recording) { digit in #expect(digit < 3) }
    let kept = try #require(await ran(digits, recording) { digit in #expect(digit < 3) }.said)
    #expect(kept.contains(" failed after 1 try "))
    #expect(kept.contains("\n                 \(line(try token()))"))
  }

  @Test func aPinnedExamplesFailureHasNoToken() async throws {
    let pinned = forAll(Digits()).example(9)
    let report = try #require(
      await ran(pinned, ["PROPTASTIC_TOKENS": "on"]) { _ in #expect(Bool(false)) }.said)
    #expect(report.contains(" failed on example 1 of 1"))
    #expect(!report.contains("replay:"))
    #expect(try package.event()["token"] == nil)
  }

  @Test func everyFailureHasAReplayLineWhenAsked() async throws {
    let report = try #require(
      await ran(forAll(Digits()), ["PROPTASTIC_TOKENS": "true"]) { digit in
        #expect(digit < 3)
      }.said)
    #expect(
      report.contains(
        "pin it: .example(3 as UInt64)\n                 \(line(try token()))\n"
          + "                  rerun: "))
  }

  @Test func withNoCommandKnownTheReplayLineIsTheVariableAlone() async throws {
    let said = await reported { reporting in
      await forAll(orders()).seed(0x5eed).check(
        reporting: reporting, keeping: package.origin, launch: Launch(environment: [:])
      ) { order in #expect(!order.large) }
    }
    #expect(
      try #require(said.only).hasSuffix(
        "\n                 replay: PROPTASTIC_REPLAY=\(try token())"))
  }

  /// Its choices give a token its length: 12 characters, then 2 for each digit and 3 for a ten.
  @Test(arguments: [(1, "", true), (10, "", false), (10, "on", true)])
  func aTokenOfAThousandCharactersIsTheLongestShownUnlessAsked(
    first: UInt64, tokens: String, shown: Bool
  ) async throws {
    let wide = lists(integers(UInt64.self).atLeast(0).atMost(99)).ofSize(494)
    let choices = Choices(under(99, [first] + Array(repeating: 1, count: 493)))
    let token = try #require(Token(of: id, choices, tzdb: nil)).description
    #expect(token.count == (first == 1 ? 1_000 : 1_001))
    let settings = ["PROPTASTIC_REPLAY": token, "PROPTASTIC_TOKENS": tokens]
    let report = try #require(
      await ran(forAll(wide), settings) { _ in #expect(Bool(false)) }.said)
    #expect(report.contains(" --replay=\(token)") == shown)
    #expect(report.contains("replay:") == shown)
    #expect(try self.token() == token)
  }

  @Test func aTokenRunsItsInputAloneAndFailsUnshrunk() async throws {
    _ = try await failingOnLarge()
    let token = try token()
    let seen = Seen()
    let replaying = ["PROPTASTIC_REPLAY": token, "PROPTASTIC_SEED": "0x7"]
    let property = forAll(orders()).tries(50).example(Purchase(0, open: true))
    let report = try #require(
      await ran(property, replaying) { order in
        seen.add(order.description)
        #expect(order.held < 7)
      }.said)
    #expect(seen.all == ["1000 shut"])
    #expect(
      report.hasSuffix(
        "\n\n\(name) failed on the replayed input\n  counterexample: 1000 shut\n"
          + "          \(line(token))"))
    let event = try package.event()
    #expect(event["reason"] as? String == "property-failed")
    #expect(event["token"] as? String == token)
    #expect(event["seed"] as? String == "0x7")
    #expect(event["tries"] as? Int == 0)
    #expect(event["fromCorpus"] as? Bool == false)
    #expect(event["shrunk"] as? Bool == false)
    #expect(event["rerun"] is String == false)
    #expect(package.manifest?.only?.tries == 50)
  }

  @Test func aTokenAPinHoldsStillShowsThePinAndIsSavedNotKept() async throws {
    let digits = forAll(Digits()).seed(0x5eed)
    _ = await ran(digits) { digit in #expect(digit < 3) }
    let token = try token()
    for file in Store.texts(in: package.dir.appendingPathComponent("counterexamples")) {
      try FileManager.default.removeItem(at: file)
    }
    let recording = ["PROPTASTIC_REPLAY": token, "PROPTASTIC_CORPUS_RECORD": "true"]
    let report = try #require(await ran(digits, recording) { digit in #expect(digit < 3) }.said)
    #expect(
      report.hasSuffix(
        "  counterexample: 3\n          pin it: .example(3 as UInt64)\n          \(line(token))"))
    #expect(try #require(package.saved.only).hasSuffix("choices=3/9\n"))
    #expect(package.entries.isEmpty)
  }

  @Test func whatAnAgentReadsFirstSaysItWasReplayed() async throws {
    _ = try await failingOnLarge()
    let agent = ["PROPTASTIC_REPLAY": try token(), "PROPTASTIC_AGENT": "on"]
    #expect(
      try await failingOnLarge(agent).hasPrefix(
        "proptastic: FAIL · a property failed on the replayed input\n"))
  }

  @Test func aTokenWhoseInputPassesSaysSoAndChangesNoFile() async throws {
    _ = try await failingOnLarge()
    let (token, saved) = (try token(), package.saved)
    let seen = Seen()
    let replaying = ["PROPTASTIC_REPLAY": token, "PROPTASTIC_SEED": "0x7"]
    let (said, told) = await ran(forAll(orders()), replaying) { order in
      seen.add(order.description)
    }
    #expect(said == nil)
    #expect(told == ["\(name) passed on the replayed input"])
    #expect(seen.all == ["1000 shut"])
    #expect(package.saved == saved)
    let event = try package.event()
    #expect(event["reason"] as? String == "property-passed")
    #expect(event["token"] as? String == token)
    #expect(event["tries"] as? Int == 1)
    #expect(event["discarded"] as? Int == 0)
    #expect(event["seed"] as? String == "0x7")
    #expect(event["corpus"] as? Int == 0)
    #expect(event["profile"] as? String == "local")
    #expect((event["statistics"] as? [String: Any])?.isEmpty == true)
    #expect((0..<60_000).contains(try #require(event["durationMs"] as? Int)))
    #expect(event["howSure"] == nil)
  }

  @Test func anInputTheCheckNowAssumesAwayIsDiscardedNotPassed() async throws {
    _ = try await failingOnLarge()
    let (said, told) = await ran(forAll(orders()), ["PROPTASTIC_REPLAY": try token()]) { order in
      try assume(order.held < 1_000)
    }
    #expect(said == nil)
    #expect(told == ["\(name) discarded the replayed input: assume"])
    #expect(try package.event()["tries"] as? Int == 0)
    #expect(try package.event()["discarded"] as? Int == 1)
  }

  @Test func aTokenForOtherDomainsIsRefusedBeforeItsCheckRuns() async throws {
    _ = try await failingOnLarge()
    let token = try token()
    let replaying = ["PROPTASTIC_REPLAY": token]
    let ran = Seen()
    // A value past its bound, and one that fits, but under another bound.
    for most in [999, 4_999] {
      let said = await self.ran(forAll(orders(upTo: most)), replaying) { _ in ran.add("ran") }.said
      #expect(said == misfit(token), "\(most)")
    }
    // Fewer draws, and more.
    let held = integers(Int.self).atLeast(0).atMost(5_000)
    let fewer = await self.ran(forAll(held), replaying) { _ in ran.add("ran") }.said
    #expect(fewer == misfit(token))
    let more = domain(orders(), booleans()) { order, _ in order }
    #expect(await self.ran(forAll(more), replaying) { _ in ran.add("ran") }.said == misfit(token))
    #expect(ran.all.isEmpty)
  }

  @Test func anotherTestsTokenIsRefusedThoughItsDomainsAreTheSame() async throws {
    let choices = Choices([Choice(value: 1_000, bound: 5_000), Choice(value: 0, bound: 1)])
    let other = try #require(Token(of: "A.B/c()", choices, tzdb: nil)).description
    #expect(try await failingOnLarge(["PROPTASTIC_REPLAY": other]) == misfit(other))
    let own = try #require(Token(of: id, choices, tzdb: nil)).description
    let report = try await failingOnLarge(["PROPTASTIC_REPLAY": own])
    #expect(report.contains(" failed on the replayed input\n"))
  }

  @Test func aDomainWithNoValuesIsSaidAsAnyRunSaysIt() async throws {
    let empty = forAll(integers(Int.self).atLeast(1).atMost(0))
    let said = await ran(empty, ["PROPTASTIC_REPLAY": "pt1_50f2b393_1"]) { _ in }.said
    #expect(try #require(said).contains("has no values"))
  }

  /// What the tries follow judged them once they ran, so the replay runs again, to fail where it
  /// says.
  @Test func aRunJudgedLaterReplaysItsInputAgain() async throws {
    _ = try await failingOnLarge()
    let replaying = ["PROPTASTIC_REPLAY": try token()]
    for (later, runs) in [(false, 1), (true, 2)] {
      let seen = Seen()
      let judging = Judging(unmet: "never", later: later)
      let (said, told) = await ran(forAll(orders()), replaying, following: judging) { order in
        seen.add(order.description)
      }
      #expect(said == nil)
      #expect(told == ["\(name) passed on the replayed input"])
      #expect(seen.all == Array(repeating: "1000 shut", count: runs))
    }
  }

  @Test func aRegionZonesTokenNamesItsTzdbAndSaysWhenItDiffers() async throws {
    let zones = forAll(zonedTimes).seed(1)
    let inLondon = { (at: ZonedDateTime) in
      try #require(!at.description.contains("[Europe/London]"))
    }
    _ = await ran(zones, [:], inLondon)
    let token = try token()
    #expect(token.hasSuffix("_tz\(tzdb)"))
    let same = await ran(zones, ["PROPTASTIC_REPLAY": token], inLondon).said
    #expect(try #require(same).contains(" failed on the replayed input\n"))
    #expect(same?.contains("! ") == false)
    let older = [
      "PROPTASTIC_REPLAY": token.replacingOccurrences(of: "_tz\(tzdb)", with: "_tz1999z")
    ]
    let warned =
      "the token was made under tzdb 1999z and replayed under \(tzdb): a zone's rules may have "
      + "changed, and with them the value its choices draw"
    #expect(otherTzdbOfToken("1999z", now: tzdb) == warned)
    let flat = { (text: String?) in
      text?.split(whereSeparator: \.isWhitespace).joined(separator: " ") ?? ""
    }
    #expect(flat(await ran(zones, older, inLondon).said).hasSuffix("! " + warned))
    let told = await ran(zones, older) { _ in }.told
    #expect(flat(told.only) == "\(name) passed on the replayed input ! \(warned)")
  }
}

/// A stateful run given a replay token: its steps may be drawn as they're taken.
@Suite struct ReplayedStepsTests {
  let package: Package

  init() throws {
    package = try Package()
  }

  /// What a stateful test of `steps` reported and told, under `environment`.
  private func ran(
    _ steps: Steps<Purse>, _ environment: [String: String] = [:]
  ) async -> (said: String?, told: [String]) {
    let told = Seen()
    let said = await reported { reporting in
      var telling = reporting
      telling.tell = { line in told.add(line) }
      await forAll(steps).seed(0x5eed).check(
        reporting: telling, keeping: package.origin, launch: Launch(environment: environment))
    }
    return (said.only, told.all)
  }

  /// The token of the failure `steps` has.
  private func token(of steps: Steps<Purse>) async throws -> String {
    _ = await ran(steps)
    return try #require(try package.event()["token"] as? String)
  }

  @Test func stepsDrawnBeforeTheyRunAreRefusedBeforeTheyRun() async throws {
    let token = try await token(of: purse())
    let taken = Seen()
    let other = steps { Purse() }.step("pay", integers(Int64.self).atLeast(1).atMost(99)) { _, _ in
      taken.add("pay")
    }
    .step("spend", integers(Int64.self).atLeast(1).atMost(99)) { _, _ in taken.add("spend") }
    let said = await ran(other, ["PROPTASTIC_REPLAY": token]).said
    #expect(try #require(said).contains(" doesn't fit "))
    #expect(taken.all.isEmpty)
    let replayed = try #require(await ran(purse(), ["PROPTASTIC_REPLAY": token]).said)
    #expect(replayed.contains(" failed on the replayed input\n   steps: 1. spend(1)"))
  }

  @Test func stepsDrawnAsTheyreTakenReplayAndMayGoOnPastThem() async throws {
    let token = try await token(of: spendingUpTo(over: 1))
    let failed = try #require(
      await ran(spendingUpTo(over: 1), ["PROPTASTIC_REPLAY": token]).said)
    #expect(failed.contains(" failed on the replayed input\n   steps: 1. spend(1)"))
    // The same choices, and debt let be, so the run goes on past where it stopped.
    let lenient = steps { Purse() }
      .step("pay", cents()) { purse, cents in purse.cents += cents }
      .step(
        "spend",
        fromState { (purse: Purse) in integers(Int64.self).atLeast(1).atMost(purse.cents + 1) }
      ) { purse, cents in purse.cents = max(0, purse.cents - cents) }
      .when { purse in purse.cents + 1 > 0 }
    let (said, told) = await ran(lenient, ["PROPTASTIC_REPLAY": token])
    #expect(said == nil)
    #expect(told.only?.hasSuffix(" passed on the replayed input") == true)
  }

  @Test func anotherTestsStepsDrawnAsTheyreTakenAreRefusedOnceTheyRan() async throws {
    let token = try await token(of: spendingUpTo(over: 1))
    let other = "pt1_00000000" + token.dropFirst(12)
    let said = await ran(spendingUpTo(over: 1), ["PROPTASTIC_REPLAY": other]).said
    #expect(
      try #require(said).hasPrefix("proptastic: the replay token pt1_00000000_… doesn't fit "))
  }
}
