import Foundation
import Testing

@testable import Proptastic

/// A stopwatch each draw of which takes `each`, so a test of `slow` waits on no clock.
func drawingTakes(_ each: Duration) -> Stopwatch {
  Stopwatch { { each } }
}

@Suite struct HealthTests {
  @Test func aRunThatDiscardsMostOfItsTriesFailsTheFilterCheck() async {
    let said = await told(forAll(Wide()).seed(0x5eed)) { number in try assume(number < 10_000) }
    #expect(
      said.issues == [
        """
        aRunThatDiscardsMostOfItsTriesFailsTheFilterCheck() failed a health check (seed 0x5eed)
          filter: 93 of the first 100 tries were discarded, over 3 in 4
          ! build values that meet the filter, in place of discarding the rest
          ! or say why it's fine: .allow("filter", "…")
        """
      ])
  }

  @Test func aFilterThatRejectsMostOfWhatItDrawsFailsTheFilterCheck() async {
    let roundLots = Wide().filter { number in number % 100 == 0 }
    let said = await told(forAll(roundLots).seed(0x5eed)) { lot in #expect(lot % 100 == 0) }
    #expect(
      said.issues == [
        """
        aFilterThatRejectsMostOfWhatItDrawsFailsTheFilterCheck() failed a health check \
        (seed 0x5eed)
          filter: filters rejected 6,562 of the 6,624 values they drew in the first 100 tries, \
        over 3 in 4
          ! build values that meet the filter, in place of discarding the rest
          ! or say why it's fine: .allow("filter", "…")
        """
      ])
  }

  @Test func drawsOfOverTenThousandChoicesFailTheLargeCheckOnFewerTriesToo() async {
    let long = lists(booleans()).ofSize(10_001)
    let said = await told(forAll(long).seed(0x5eed).tries(20)) { _ in }
    #expect(
      said.issues == [
        """
        drawsOfOverTenThousandChoicesFailTheLargeCheckOnFewerTriesToo() failed a health check \
        (seed 0x5eed)
          large: 20 of the first 20 draws took over 10,000 choices each, over 1 in 4
          ! bound the sizes: .ofSize(atMost: …), .ofLength(atMost: …) or averageSize(…)
          ! or say why it's fine: .allow("large", "…")
        """
      ])
  }

  @Test func fewerThanTwentyDrawsAreNotJudged() async {
    let long = lists(booleans()).ofSize(10_001)
    let said = await told(forAll(long).seed(0x5eed).tries(19)) { _ in }
    #expect(said.issues.isEmpty)
  }

  @Test func drawingSlowlyOnlyWarnsNamingTheWorkFirst() async {
    let (issues, notes) = await Stopwatch.$drawing.withValue(drawingTakes(.milliseconds(20))) {
      let notes = Seen()
      let issues = await reported { said in
        var reporting = said
        reporting.warn = notes.add
        await forAll(Wide()).seed(0x5eed).check(reporting: reporting) { _ in }
      }
      return (issues, notes.all)
    }
    #expect(issues.isEmpty)
    #expect(
      notes == [
        """
        proptastic: drawingSlowlyOnlyWarnsNamingTheWorkFirst() drew slowly (seed 0x5eed)
          ! slow: drawing the first 100 tries' values took 2.0 s, not counting the checks
          ! look for costly work in map, filter or flatMap: do it once, outside the domain, or \
        in the check
          ! or bound the sizes: .ofSize(atMost: …), .ofLength(atMost: …) or averageSize(…)
          ! or say why it's fine: .allow("slow", "…")
        """
      ])
  }

  @Test func anAllowedCheckIsntMade() async {
    let said = await Stopwatch.$drawing.withValue(drawingTakes(.seconds(1))) {
      let notes = Seen()
      let issues = await reported { said in
        var reporting = said
        reporting.warn = notes.add
        let everything = forAll(
          Wide().filter { number in number % 100 == 0 }, lists(booleans()).ofSize(10_001)
        )
        .allow("filter", "this test shows the filter's cost").allow("large", "and the size's")
        .allow("slow", "and the time's").seed(0x5eed).tries(30)
        await everything.check(reporting: reporting) { _, _ in }
      }
      return issues + notes.all
    }
    #expect(said.isEmpty)
  }

  @Test func aNameThatIsntACheckIsRefused() async {
    let refused =
      "proptastic: .allow(…) names a health check, one of filter, large, slow or nondeterministic, not size"
    let said = await told(forAll(Wide()).allow("size", "long lists are the point")) { _ in }
    #expect(said.issues == [refused])
    let stateful = await reported { reporting in
      await forAll(purse()).allow("size", "why").check(reporting: reporting)
    }
    #expect(stateful == [refused])
    let threaded = await reported { reporting in
      await forAll(tallies()).threads(2).allow("size", "why").check(reporting: reporting)
    }
    #expect(threaded == [refused])
  }

  @Test func eachCheckIsJudgedOnceOnTheFirstHundredRandomDraws() {
    var health = Health()
    let source = Source.replay([Choice]())
    for _ in 0..<19 { health.count(source, discarded: true, took: .zero) }
    #expect(!health.waiting && !health.full)
    health.count(source, discarded: true, took: .zero)
    #expect(health.waiting && !health.full)
    for _ in 0..<80 { health.count(source, discarded: true, took: .zero) }
    #expect(health.full)
    #expect(
      health.judge() == [
        Fact(key: "filter", value: "100 of the first 100 tries were discarded, over 3 in 4")
      ])
    #expect(!health.waiting && !health.full)
    health.count(source, discarded: false, took: .seconds(5))
    #expect(health.slow("slow", facts: [], width: 100) == nil)
  }

  @Test func justThreeInFourIsHealthy() {
    var health = Health()
    let source = Source.replay([Choice]())
    for index in 0..<100 {
      health.count(source, discarded: index % 4 != 0, took: .milliseconds(10))
    }
    #expect(health.judge().isEmpty)
    #expect(health.slow("slow", facts: [], width: 100) == nil)
  }

  @Test func aDrawOfJustTenThousandChoicesIsntLargeNorOneInFourOfThem() {
    let (large, most) = (Source.random(1), Source.random(2))
    _ = large.draw(lists(booleans()).ofSize(10_001))
    _ = most.draw(lists(booleans()).ofSize(10_000))
    var health = Health()
    for index in 0..<100 {
      health.count(index % 4 == 0 ? large : most, discarded: false, took: .zero)
    }
    #expect(health.judge().isEmpty)
  }

  @Test func filtersRejectingJustThreeInFourOrOfTooFewValuesAreHealthy() {
    let source = Source.random(1)
    source.filtered = (drew: 20, rejected: 15)
    var health = Health()
    health.count(source, discarded: false, took: .zero)
    #expect(health.judge().isEmpty)
    source.filtered = (drew: 19, rejected: 19)
    var few = Health()
    few.count(source, discarded: false, took: .zero)
    #expect(few.judge().isEmpty)
    source.filtered = (drew: 20, rejected: 16)
    var most = Health()
    most.count(source, discarded: false, took: .zero)
    #expect(most.judge().map(\.key) == ["filter"])
  }

  @Test func aFailedOrSlowCheckSaysItsRerunLine() async throws {
    let host = Launch(
      environment: ["PROPTASTIC_SEED": "0x5eed"], arguments: ["--testing-library", "swift-testing"])
    let line =
      "rerun: PROPTASTIC_SEED=0x5eed swift test --filter "
      + "'ProptasticTests.HealthTests/aFailedOrSlowCheckSaysItsRerunLine\\('"
    let (issues, notes) = await Stopwatch.$drawing.withValue(drawingTakes(.seconds(1))) {
      let notes = Seen()
      let issues = await reported { said in
        var reporting = said
        reporting.warn = notes.add
        await forAll(Wide()).check(reporting: reporting, launch: host) { number in
          try assume(number < 10_000)
        }
      }
      return (issues, notes.all)
    }
    #expect(try #require(issues.only).contains("\n   \(line)\n"))
    #expect(try #require(notes.only).contains("\n  \(line)\n"))
  }

  @Test func theTimeDrawingTookIsSaidToATenthOfASecond() {
    var health = Health()
    let source = Source.replay([Choice]())
    for _ in 0..<100 { health.count(source, discarded: false, took: .milliseconds(15)) }
    let warned = health.slow("slow", facts: [], width: 100)
    #expect(warned?.contains("took 1.5 s, not counting the checks") == true)
  }
}
