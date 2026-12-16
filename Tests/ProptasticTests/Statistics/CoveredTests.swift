import Foundation
import Testing

@testable import Proptastic

/// A number below 100,000, each as likely as another: more values than any run here tries, so no pass hints to
/// check them all.
struct Wide: Domain {
  typealias Value = UInt64

  func draw(_ source: Source) -> UInt64 { source.even(99_999) }
}

@Suite struct CoveredTests {
  @Test func aFailureShowsTheClassifyTableUnderItsReport() async throws {
    let said = await told(forAll(Wide()).seed(0x5eed)) { digit in
      classify(digit < 50_000, "small")
      classify(digit >= 90_000, "high")
      #expect(digit < 94_000)
    }
    let report = try #require(said.issues.only)
    #expect(
      report.hasSuffix(
        """
        aFailureShowsTheClassifyTableUnderItsReport() failed after 3 tries (seed 0x5eed)
          shrunk counterexample: 94000
                         pin it: .example(94000 as UInt64)

          classify    tries
          small           0    0.0%
          high            2   66.7%  █████████████▍
        """))
  }

  @Test func aPassSaysNothingOfItsLabelsUnlessAsked() async {
    let said = await told(forAll(Wide()).seed(0x5eed)) { digit in classify(digit < 50_000, "small")
    }
    #expect(said.lines.isEmpty && said.issues.isEmpty)
  }

  @Test func withStatisticsOnAPassPrintsWhatItsTriesMarked() async {
    let on: Launch = ["PROPTASTIC_STATISTICS": "on"]
    let said = await told(forAll(Wide()).seed(0x5eed), launch: on) { digit in
      classify(true, "every try")
      try assume(digit >= 10_000)
      classify(digit < 50_000, "small")
    }
    #expect(said.issues.isEmpty)
    #expect(
      said.lines == [
        """
        withStatisticsOnAPassPrintsWhatItsTriesMarked() passed 100 tries · 9 discarded
          classify     tries
          every try      100  100.0%  ████████████████████
          small           25   25.0%  █████
        """
      ])
  }

  @Test func withStatisticsOnAPassWithNoLabelsPrintsNothing() async {
    let on: Launch = ["PROPTASTIC_STATISTICS": "on"]
    let said = await told(forAll(Wide()).seed(0x5eed), launch: on) { _ in }
    #expect(said.lines.isEmpty && said.issues.isEmpty)
  }

  @Test func aLabelSurelyTooRareFailsTheRunWithNoCounterexample() async {
    let said = await told(forAll(Wide()).seed(0x5eed)) { digit in
      require(50, digit < 10_000, "below 10,000")
      require(10, digit < 9_000, "below 9,000")
    }
    #expect(
      said.issues == [
        """
        aLabelSurelyTooRareFailsTheRunWithNoCounterexample() covered too little in 100 tries \
        (seed 0x5eed)
          too rare: "below 10,000" in 3 of 100 tries (3%), needs 50%
          ! draw it more often: weighted(…), .edges(…), averageSize(…) or a domain of its own
            or check one input you know every run: .example(…), in place of require

          classify        tries
          below 10,000        3    3.0%  ▋
          below 9,000         2    2.0%  ▍
        """
      ])
  }

  @Test func aShareClearlyMetPassesOnItsTries() async {
    let tries = Seen()
    let said = await told(
      forAll(Wide()).seed(0x5eed).allow("nondeterministic", "it counts its tries")
    ) { digit in
      tries.add("\(digit)")
      require(5, digit < 50_000, "small")
    }
    #expect(said.lines.isEmpty && said.issues.isEmpty)
    #expect(tries.all.count == 100)
  }

  @Test func aShareTheTriesCantTellDrawsMoreThenSaysItsIncomplete() async {
    let tries = Seen()
    let said = await told(
      forAll(Wide()).seed(0x5eed).allow("nondeterministic", "it counts its tries")
    ) { digit in
      tries.add("\(digit)")
      require(10, digit < 9_000, "below 9,000")
    }
    #expect(said.issues.isEmpty)
    #expect(tries.all.count == 6_400)
    #expect(
      said.lines == [
        """
        aShareTheTriesCantTellDrawsMoreThenSaysItsIncomplete() passed, but its coverage is \
        incomplete after 6,400 tries (seed 0x5eed)
          incomplete: "below 9,000" in 559 of 6,400 tries (8.73%), needs 10%
             leaning: neither way yet; a call needs 1 in 1,000,000,000
          ! more tries settle it, .tries(…), and so does drawing it more often: weighted(…), \
        .edges(…),
            averageSize(…), or a share asked for that the tries clear
          ! PROPTASTIC_INCOMPLETE=fail fails the property on it, as for CI
        """
      ])
  }

  @Test func incompleteFailsWhenSaidTo() async {
    // With the statistics on, a pass would print them: a failure prints nothing.
    let fail: Launch = ["PROPTASTIC_INCOMPLETE": "fail", "PROPTASTIC_STATISTICS": "on"]
    let said = await told(forAll(Wide()).seed(0x5eed), launch: fail) { digit in
      require(10, digit < 9_000, "below 9,000")
    }
    #expect(said.lines.isEmpty)
    #expect(
      said.issues == [
        """
        incompleteFailsWhenSaidTo() failed: its coverage is incomplete after 6,400 tries \
        (seed 0x5eed)
          incomplete: "below 9,000" in 587 of 6,400 tries (9.17%), needs 10%
             leaning: neither way yet; a call needs 1 in 1,000,000,000
          ! more tries settle it, .tries(…), and so does drawing it more often: weighted(…), \
        .edges(…),
            averageSize(…), or a share asked for that the tries clear

          classify       tries
          below 9,000      587    9.2%  █▉
        """
      ])
  }

  @Test func aFailureAmongTheTriesDrawnAgainIsReportedAsAny() async throws {
    let tries = Seen()
    let said = await told(forAll(Wide()).seed(0x5eed)) { digit in
      tries.add("\(digit)")
      require(10, digit < 9_000, "below 9,000")
      #expect(tries.all.count < 150)
    }
    let report = try #require(said.issues.only, "\(said.issues)")
    #expect(
      report.hasSuffix(
        """
        aFailureAmongTheTriesDrawnAgainIsReportedAsAny() failed after 150 tries (seed 0x5eed)
          shrunk counterexample: 0
                  fails for any: the value
                         pin it: .example(0 as UInt64)

          classify       tries
          below 9,000       14    9.3%  █▉
        """))
  }

  @Test func everyValueIsCountedSoAShareBelowIsTooRare() async throws {
    let said = await told(forAll(Digits()).exhaustively()) { digit in
      require(20, digit == 0, "zero")
    }
    let report = try #require(said.issues.only)
    #expect(
      report.hasPrefix(
        "everyValueIsCountedSoAShareBelowIsTooRare() covered too little in 10 tries (seed 0x"))
    #expect(
      report.hasSuffix(
        """
        )
          too rare: "zero" in 1 of 10 tries (10%), needs 20%
          ! draw it more often: weighted(…), .edges(…), averageSize(…) or a domain of its own
            or check one input you know every run: .example(…), in place of require

          classify    tries
          zero            1   10.0%  ██
        """))
  }

  @Test func aSharePastItsBudgetIsJudgedOnTheTriesItMade() async {
    let budget: Launch = ["PROPTASTIC_BUDGET": "2s"]
    let (lines, issues) = await Stopwatch.$current.withValue(Ticking().stopwatch) {
      await told(forAll(Wide()).seed(0x5eed), launch: budget) { digit in
        require(10, digit < 9_000, "below 9,000")
      }
    }
    #expect(issues.isEmpty)
    #expect(
      lines == [
        """
        aSharePastItsBudgetIsJudgedOnTheTriesItMade() passed, but its coverage is incomplete \
        after 2 tries (seed 0x5eed)
          incomplete: "below 9,000" in 1 of 2 tries (50%), needs 10%
             leaning: neither way yet; a call needs 1 in 1,000,000,000
          ! more tries settle it, .tries(…), and so does drawing it more often: weighted(…), \
        .edges(…),
            averageSize(…), or a share asked for that the tries clear
          ! PROPTASTIC_INCOMPLETE=fail fails the property on it, as for CI
        """
      ])
  }

  @Test func aPercentOutOfRangeFailsTheTry() async throws {
    let said = await told(forAll(Wide()).seed(0x5eed)) { _ in require(0, true, "never") }
    let report = try #require(said.issues.only)
    #expect(
      report.contains("proptastic: require(…) needs a percent above 0 and at most 100, not 0\n\n"),
      "\(report)")
  }

  @Test func aLabelAskedForTwoSharesFailsTheTry() async throws {
    let said = await told(forAll(Wide()).seed(0x5eed)) { _ in
      require(10, true, "full")
      require(20, true, "full")
    }
    let report = try #require(said.issues.only)
    #expect(
      report.contains(
        "proptastic: require(…) asked for \"full\" at 10% and at 20%: one share for each label"),
      "\(report)")
  }

  @Test func aPassAndAFailureRecordTheirLabelsAndAnIncompletePassItsLabels() async throws {
    let package = try Package()
    let passed = forAll(Wide()).seed(0x5eed)
    _ = await reported { reporting in
      await passed.check(reporting: reporting, keeping: package.origin) { digit in
        classify(digit < 50_000, "small")
        require(10, digit < 9_000, "below 9,000")
      }
    }
    let event = try package.event()
    #expect(event["statistics"] as? [String: Int] == ["small": 3_163, "below 9,000": 594])
    let incomplete = try #require((event["incomplete"] as? [[String: Any]])?.only)
    #expect(incomplete["label"] as? String == "below 9,000")
    #expect(incomplete["leans"] as? String == "neither")
    #expect(incomplete["certainty"] as? Double == 1e-9)
    try await failureRecordsItsLabels(in: package)
  }

  /// A failure in `package` records its labels in its event, and its report shows them.
  func failureRecordsItsLabels(in package: Package) async throws {
    let passed = forAll(Wide()).seed(0x5eed)
    _ = await reported { reporting in
      await passed.check(reporting: reporting, keeping: package.origin) { digit in
        classify(digit < 50_000, "small")
        #expect(digit < 97_000)
      }
    }
    let failed = try package.event()
    #expect(failed["statistics"] as? [String: Int] == ["small": 24])
    #expect(
      (failed["rendered"] as? String)?.hasSuffix(
        """
        failed after 50 tries (seed 0x5eed)
          shrunk counterexample: 97000
                         pin it: .example(97000 as UInt64)

          classify    tries
          small          24   48.0%  █████████▋
        """) == true)
  }

  @Test func aReplayOfTheCorpusAloneDrawsNoMoreTries() async throws {
    let package = try Package()
    let corpus = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.CoveredTests/aReplayOfTheCorpusAloneDrawsNoMoreTries()",
      shape: "ProptasticTests.Digits")
    for text in ["1/9", "2/9", "3/9"] { try corpus.add(try choices(text), input: text) }
    let (tried, lines) = (Seen(), Seen())
    let reporting = Reporting(say: { _ in }, tell: lines.add)
    await forAll(Digits()).tries(0).check(reporting: reporting, keeping: package.origin) { digit in
      tried.add("\(digit)")
      require(50, digit == 1, "one")
    }
    #expect(tried.all == ["1", "2", "3"])
    #expect(lines.all.first?.contains("incomplete after 3 tries") == true)
  }

  @Test func aRunTooRareOrIncompleteSaysItsRerunLine() async throws {
    let filter =
      "swift test --filter 'ProptasticTests.CoveredTests/aRunTooRareOrIncompleteSaysItsRerunLine\\('"
    let line = "PROPTASTIC_SEED=0x5eed " + filter
    let host = Launch(
      environment: ["PROPTASTIC_SEED": "0x5eed"], arguments: ["--testing-library", "swift-testing"])
    let rare = await told(forAll(Wide()), launch: host) { number in
      require(50, number < 10_000, "low")
    }
    #expect(try #require(rare.issues.only).contains("\n     rerun: \(line)\n"))
    let unsure = await told(forAll(Wide()), launch: host) { number in
      require(10, number < 9_000, "below 9,000")
    }
    #expect(try #require(unsure.lines.only).contains("\n       rerun: \(line)\n"))
  }

  @Test func aShareOfAllTheTriesCanBeAskedButNoMore() async throws {
    let all = await told(forAll(Wide()).seed(0x5eed)) { _ in require(100, true, "every try") }
    #expect(all.issues.isEmpty)
    let more = await told(forAll(Wide()).seed(0x5eed)) { _ in require(100.000_001, true, "more") }
    #expect(try #require(more.issues.only).contains("not 100.000001\n"))
  }
}
