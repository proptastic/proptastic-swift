import Foundation
import Testing

@testable import Proptastic

/// What following `LeapYear` on `property` reported, and the lines its pass told, the code
/// answering as `answer` says, its files kept by `origin`, if any.
private func followed(
  _ property: Property<UInt64>, keeping origin: Origin? = nil,
  starting: (Settings) throws(ModelFailure) -> ModelSession = startingLeapYear,
  _ answer: @escaping (UInt64) throws -> Bool
) async -> (said: [String], told: [String]) {
  let told = Seen()
  let said = await reported { reporting in
    var telling = reporting
    telling.tell = { line in told.add(line) }
    await property.follows(reporting: telling, keeping: origin, starting: starting, answer)
  }
  return (said, told.all)
}

/// `LeapYear`, started in memory whatever the settings.
private func startingLeapYear(_: Settings) throws(ModelFailure) -> ModelSession {
  try leapYear()
}

/// Years, as digits: 0 to 9.
private var years: Property<UInt64> { forAll(Digits()) }

@Suite struct FollowsTests {
  @Test func aPassSaysWhatItFollowedHowOftenEachOutcomeCameUpAndHowSure() async throws {
    let (said, told) = await followed(years.seed(0x5eed).tries(20)) { year in year % 4 == 0 }
    #expect(said.isEmpty)
    // The model's claim, then the pass's own line, as any pass over few values has (decision 47).
    #expect(told.count == 2)
    let claim = try #require(told.first)
    #expect(
      told.last == "aPassSaysWhatItFollowedHowOftenEachOutcomeCameUpAndHowSure() passed 20 tries · "
        + "this draws 10 ways: .exhaustively() checks them all")
    let first = claim.split(separator: "\n")[0]
    #expect(
      first.hasPrefix(
        "followed model LeapYear 1.2.0 on 20 tries (command; proved leap_iff) · outcomes leap "))
    #expect(first.contains(" · common "))
    #expect(
      claim.split(separator: "\n")[1]
        == "  how sure: 0 of 20 tries failed, so under 14% of inputs drawn this way fail it (95% "
        + "confidence)")
  }

  @Test func explainedAPassSaysItsLongFormUnderItsLine() async throws {
    let told = Seen()
    let said = await reported { reporting in
      var telling = reporting
      telling.tell = { line in told.add(line) }
      await years.seed(0x5eed).tries(20).follows(
        reporting: telling, launch: ["PROPTASTIC_EXPLAIN": "1"], starting: startingLeapYear
      ) { year in year % 4 == 0 }
    }
    #expect(said.isEmpty)
    let lines = try #require(told.all.first).split(separator: "\n")
    #expect(lines[1].hasPrefix("  how sure: 0 of 20 tries failed"))
    #expect(lines[2].hasPrefix("    the tries: 20, drawn at random, and none failed."))
    // The why: line follows only the first claim the process prints, whichever test that was.
    let long = lines.filter { line in !line.hasPrefix("       why: ") }
    #expect(long.last == "    shrinking: only runs after a failure, so it has no part in a pass.")
  }

  @Test func aPasssEventSaysHowSureItIsAsItsLineDoes() async throws {
    let package = try Package()
    let leaps = { (year: UInt64) in year % 4 == 0 }
    let (said, told) = await followed(years.seed(0x5eed).tries(30), keeping: package.origin, leaps)
    #expect(said.isEmpty)
    let sure = try #require(try SaidSure(try package.event()))
    #expect(sure == .of(30, "tries"))
    #expect(try #require(told.first).split(separator: "\n")[1] == sure.line)
  }

  @Test func anAnswerTheModelDoesntGiveFailsShrunk() async throws {
    let (said, told) = await followed(years.seed(0x5eed)) { year in year % 2 == 0 }
    #expect(told.isEmpty)
    let failure = try #require(said.only)
    #expect(
      failure.hasPrefix(
        """
        does not follow model LeapYear 1.2.0 (command)
        model LeapYear said false, code said true (outcome common)

        """))
    #expect(failure.contains("  shrunk counterexample: 2\n"))
  }

  @Test func anOutcomeThatNeverCameUpFailsAPassSayingHowToSeeItAgain() async throws {
    let (said, told) = await followed(years.seed(0x5eed).example(4).tries(0)) { year in
      year % 4 == 0
    }
    #expect(told.isEmpty)
    #expect(
      try #require(said.only)
        == "model LeapYear's outcome common never came up in 1 try (seed 0x5eed), so following "
        + "it said nothing of that case: widen the domains, or say why it can't with "
        + ".unreachable(\"common\", \"…\")")
  }

  @Test func anUnreachableOutcomeIsSaidWhyAndFailsWhenItComesUp() async throws {
    let unreachable = years.example(4).tries(0).unreachable("common", "every year is a leap")
    let (said, told) = await followed(unreachable) { year in year % 4 == 0 }
    #expect(said.isEmpty)
    #expect(
      told == [
        "followed model LeapYear 1.2.0 on 1 try (command; proved leap_iff) · outcomes leap 1 · "
          + "common unreachable (every year is a leap)"
      ])
    let cameUp = years.seed(0x5eed).tries(20).unreachable("common", "every year is a leap")
    let (failed, toldOfFailed) = await followed(cameUp) { year in year % 4 == 0 }
    let failure = try #require(failed.only)
    #expect(failure.hasPrefix("model LeapYear's outcome common came up "))
    #expect(failure.hasSuffix(" (seed 0x5eed), but .unreachable said: every year is a leap"))
    #expect(toldOfFailed.isEmpty)
  }

  @Test func aPassTheModelsOutcomesFailTellsNoPassLine() async throws {
    let leaps = { (year: UInt64) in year % 4 == 0 }
    let unreachable = { (property: Property<UInt64>) in
      property.unreachable("common", "every year is a leap")
    }
    let (random, toldOfRandom) = await followed(unreachable(years.seed(0x5eed).tries(20)), leaps)
    #expect(try #require(random.only).hasPrefix("model LeapYear's outcome common came up "))
    #expect(toldOfRandom.isEmpty)
    let (every, toldOfEvery) = await followed(unreachable(years.exhaustively()), leaps)
    #expect(try #require(every.only).hasPrefix("model LeapYear's outcome common came up 7 times"))
    #expect(toldOfEvery.isEmpty)
  }

  @Test func anAnswerTheModelDoesntGiveShrinksToTheShortestInputThatFails() async throws {
    let counting = { (_: Settings) throws(ModelFailure) -> ModelSession in
      try ModelSession(kind: "command", over: ScriptedModel(countHello, answering: countAnswer))
    }
    // The counter's code wraps after 3, so it fails from the fourth increment on.
    let wrapping = { (increments: [UInt64]) in increments.indices.map { index in (index + 1) % 4 } }
    for seed: UInt64 in [0x5eed, 0x1] {
      let said = await reported { reporting in
        await forAll(lists(Digits())).seed(seed)
          .follows(reporting: reporting, starting: counting, wrapping)
      }
      let failure = try #require(said.only)
      #expect(
        failure.hasPrefix(
          "does not follow model Counter 0.1.0 (command)\nmodel Counter said [1, 2, 3, 4], code "
            + "said [1, 2, 3, 0] (outcome counted)\n"), "seed \(seed): \(failure)")
      // Any four fail, so each element is left out (decision 192).
      #expect(failure.contains("  shrunk counterexample: [_, _, _, _]\n"), "seed \(seed)")
    }
  }

  @Test func anUnreachableOutcomeTheModelHasntGotIsRefused() async throws {
    let (said, _) = await followed(years.unreachable("ordinary", "never")) { _ in true }
    #expect(
      try #require(said.only)
        == "proptastic: the model LeapYear has no outcome \"ordinary\": it has leap, common")
  }

  @Test func aModelThatCantStartFailsThePropertyWithWhy() async throws {
    let refused = { (_: Settings) throws(ModelFailure) -> ModelSession in
      throw ModelFailure(description: "proptastic: couldn't start the model")
    }
    let (said, told) = await followed(years, starting: refused) { _ in true }
    #expect(said == ["proptastic: couldn't start the model"])
    #expect(told.isEmpty)
  }

  @Test func aSettingThatCantBeReadIsSaidAlone() async throws {
    let said = await reported { reporting in
      let starting = { (_: Settings) throws(ModelFailure) in try leapYear() }
      await years.follows(
        reporting: reporting, launch: ["PROPTASTIC_TRIES": "ten"], starting: starting
      ) { _ in true }
    }
    #expect(try #require(said.only).hasPrefix("proptastic: PROPTASTIC_TRIES is ten,"))
  }

  @Test func anAnswerThatThrowsFailsTheTry() async throws {
    struct Refusal: Error, CustomStringConvertible {
      var description: String { "no answer" }
    }
    let (said, _) = await followed(years.seed(0x5eed)) { _ in throw Refusal() }
    #expect(try #require(said.only).hasPrefix("no answer\n"))
  }

  @Test func aPassWritesTheModelAndItsOutcomesInItsEvent() async throws {
    let package = try Package()
    let issues = await reported { reporting in
      await years.seed(0x5eed).tries(20).follows(
        reporting: Reporting(say: reporting.say, tell: { _ in }), keeping: package.origin,
        starting: startingLeapYear
      ) { year in year % 4 == 0 }
    }
    #expect(issues.isEmpty)
    let event = try package.event()
    #expect(event["reason"] as? String == "property-passed")
    #expect((event["model"] as? [String: Any])?["name"] as? String == "LeapYear")
    #expect(
      (event["outcomes"] as? [[String: Any]])?.map { $0["name"] as? String } == ["leap", "common"])
  }

  @Test func aModelsErrorFailsTheTry() async throws {
    let broken = { (_: Settings) throws(ModelFailure) in
      try ModelSession(
        kind: "command", over: ScriptedModel(leapHello) { _ in #"{"error":"no years"}"# })
    }
    let (said, _) = await followed(years.seed(0x5eed), starting: broken) { _ in true }
    #expect(try #require(said.only).hasPrefix("the model LeapYear said: no years\n"))
  }

  @Test func aValueOrAnAnswerThatCantBeWrittenFailsTheTry() async throws {
    let following = try Following(try leapYear(), unreachable: [])
    let unwritable = ["key": [1.5: 1]]
    #expect(throws: Unfollowed.self) {
      try following.tried([unwritable], shown: "") { true }
    }
    #expect(throws: Unfollowed.self) {
      try following.tried([4 as UInt64], shown: "4") { unwritable }
    }
    #expect(following.counts.isEmpty)
  }

  @Test func anAnswerTheModelDoesntGiveIsKeyedOnTheModelItsOtherRefusalsAreNot() throws {
    let following = try Following(try leapYear(), unreachable: [])
    let unwritable = ["key": [1.5: 1]]
    let key = { (body: () throws -> Void) in
      do {
        try body()
        return "none"
      } catch {
        return (error as? Unfollowed).map { unfollowed in unfollowed.key ?? "unkeyed" } ?? "other"
      }
    }
    #expect(
      key { try following.tried([4 as UInt64], shown: "4") { false } }
        == "follows model LeapYear 1.2.0")
    #expect(key { try following.tried([4 as UInt64], shown: "4") { unwritable } } == "unkeyed")
    #expect(key { try following.tried([unwritable], shown: "") { true } } == "unkeyed")
  }

  @Test func theSmallestInputThatReachedEachOutcomeIsKept() throws {
    let following = try Following(try leapYear(), unreachable: [])
    for year in [8, 12, 4, 400, 1, 3] as [UInt64] {
      try following.tried([year], shown: "\(year)") { year % 4 == 0 }
    }
    #expect(following.smallest == ["leap": "4", "common": "1"])
    #expect(following.counts == ["leap": 4, "common": 2])
    #expect(Following.smaller("9", than: "10"))
    #expect(!Following.smaller("10", than: "9"))
    #expect(!Following.smaller("2", than: "2"))
  }

  @Test func aPasssEventNamesTheModelAndWhatEachOutcomeReached() throws {
    let unreachable = [Unreachable(outcome: "common", reason: "leap years only")]
    let following = try Following(try leapYear(), unreachable: unreachable)
    try following.tried([4 as UInt64], shown: "4") { true }
    let said = following.said.map { name, value in "\(name)=\(value.text)" }
    #expect(
      said == [
        #"model={"name":"LeapYear","version":"1.2.0","kind":"command","proved":["leap_iff"]}"#,
        #"outcomes=[{"name":"leap","about":"divisible by 4","count":1,"smallest":"4"},"#
          + #"{"name":"common","about":null,"count":0,"unreachable":"leap years only"}]"#,
      ])
  }

  @Test func aModelStartsInThePackagesRootElseWhereTheTestsRun() {
    let here = Origin(fileID: "", filePath: #filePath, line: 1)
    let root = Property<UInt64>.root(of: here).appendingPathComponent("Package.swift")
    #expect(FileManager.default.fileExists(atPath: root.path))
    let current = FileManager.default.currentDirectoryPath
    #expect(Property<UInt64>.root(of: nil).path == current)
  }

  @Test func aFailureAfterTheTriesSaysTheSeedThenTheRerunLine() throws {
    let following = try Following(try leapYear(), unreachable: [])
    try following.tried([1 as UInt64], shown: "1") { false }
    let failure = following.floor(seed: Seed(0x5eed), rerun: "swift test --filter 'leap'")
    #expect(failure?.name == "leap")
    #expect(
      failure?.message
        == "model LeapYear's outcome leap (divisible by 4) never came up in 1 try (seed 0x5eed), "
        + "so following it said nothing of that case: widen the domains, or say why it can't with "
        + ".unreachable(\"leap\", \"…\")\n  rerun: swift test --filter 'leap'")
  }

  @Test func theWhyLineFollowsTheFirstClaimAProcessPrintsAlone() throws {
    let following = try Following(try leapYear(), unreachable: [])
    try following.tried([4 as UInt64], shown: "4") { true }
    let pointed = Pointed()
    let guide = "\n       why: https://docs.proptastic.io/concepts/how-sure-is-a-pass/"
    #expect(following.claim(random: 1, pointed: pointed, explain: false).hasSuffix(guide))
    #expect(!following.claim(random: 1, pointed: pointed, explain: false).hasSuffix(guide))
    #expect(!following.claim(random: 0, pointed: Pointed(), explain: false).contains("how sure"))
  }
}
