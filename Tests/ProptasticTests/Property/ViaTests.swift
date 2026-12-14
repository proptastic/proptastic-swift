import Testing

@testable import Proptastic

/// `.via(…)`: where the example before it came from, shown when that example fails.
@Suite struct ViaTests {
  @Test func aFailingExampleSaysWhereItCameFrom() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).example(1).example(7).via("proptastic: c4f1a2b9e").tries(0)
        .check(reporting: reporting) { digit in #expect(digit < 5) }
    }
    #expect(
      try #require(issues.only).contains(
        #"failed on example 2 of 2 (via "proptastic: c4f1a2b9e")"#))
  }

  @Test func onlyTheExampleBeforeItIsSaidToComeFromIt() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).example(7).example(1).via("issue \u{202e}12").tries(0)
        .check(reporting: reporting) { digit in #expect(digit < 5) }
    }
    let said = try #require(issues.only)
    #expect(said.contains("failed on example 1 of 2\n"))
    #expect(!said.contains("via"))
  }

  @Test func aViaIsQuotedWithWhatCantBeSeenEscaped() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).example(7).via("issue \u{202e}12").tries(0)
        .check(reporting: reporting) { digit in #expect(digit < 5) }
    }
    #expect(try #require(issues.only).contains(#"(via "issue \u{202e}12")"#))
  }

  @Test func aViaBeforeAnyExampleIsRefusedAndNothingRuns() async {
    let ran = Seen()
    let issues = await reported { reporting in
      await forAll(Digits()).via("issue 12").example(1).check(reporting: reporting) { digit in
        ran.add("\(digit)")
      }
    }
    #expect(
      issues == ["proptastic: .via(…) says where an example came from: put it after .example(…)"])
    #expect(ran.all.isEmpty)
  }

  @Test func stepsSayWhereTheirExampleCameFromAndRefuseAViaFirst() async throws {
    let paying = steps { Purse() }.step("pay", cents()) { _, cents in #expect(cents < 5) }
    let pinned = forAll(paying).tries(0).example(step("pay", 7 as Int64)).via("issue 12")
    #expect(try await failure(pinned).contains(#"failed on example 1 of 1 (via "issue 12")"#))
    #expect(
      await failures(forAll(paying).via("issue 12")) == [
        "proptastic: .via(…) says where an example came from: put it after .example(…)"
      ])
  }

  @Test func stepsOnThreadsSayWhereTheirExampleCameFromAndRefuseAViaFirst() async throws {
    let pinned = forAll(tallies()).threads(2).tries(0)
      .example(first([step("add", 60 as Int64)]), thread([]), thread([])).via("issue 12")
    #expect(try #require(await failures(pinned).only).contains(#"(via "issue 12")"#))
    #expect(
      await failures(forAll(tallies()).threads(2).via("issue 12")) == [
        "proptastic: .via(…) says where an example came from: put it after .example(…)"
      ])
  }
}
