import Foundation
import Testing

@testable import Proptastic

/// The moment `text` is, `2001-01-01T00:00:00Z`.
private func moment(_ text: String) throws -> Date {
  try Date(text, strategy: .iso8601)
}

private var zoned: InZones<Zones> { dateTimes().inZones(zones()) }

@Suite struct ZonesTests {
  @Test func zonesAreTheListUTCFirst() throws {
    #expect(try replayed(zones(), "") == (try #require(TimeZone(identifier: "UTC")), "0/12"))
    let names = try (0..<13).map { place in try replayed(zones(), "\(place)").value.identifier }
    #expect(names[1...] == zoneNames[1...])
  }

  /// UTC never changes its offset, so nothing past it is drawn; every other zone here has.
  @Test func eachButUTCIsARegion() throws {
    let regions = try (0..<13).map { place in
      let source = Source.replay(try Choices(parsing: "\(place)"))
      _ = source.draw(zones())
      return source.drewRegionZone
    }
    #expect(regions == [false] + Array(repeating: true, count: 12))
    let transitions = Transitions(in: nil)
    #expect(try !transitions.of(#require(TimeZone(secondsFromGMT: 3_600))).isRegion)
    #expect(try transitions.of(#require(TimeZone(identifier: "Asia/Kolkata"))).isRegion)
    #expect(try transitions.of(#require(TimeZone(identifier: "Europe/London"))).edges.isEmpty)
  }

  @Test func aRegionsMomentIsAnEdgeOrNot() throws {
    let anchor = try replayed(zoned, "0 0 0 0 1")
    #expect(anchor.value.description == "2001-01-01T00:00Z[Europe/London]")
    #expect(anchor.choices.hasSuffix(" 1/12 0/0"))
    #expect(try !replayed(zoned, "").choices.hasSuffix("0/0"))
  }

  /// Java's draws from the same choices: the change nearest the anchor, then a second, an hour or a
  /// day either side of it.
  @Test func anEdgeIsNearAChangeTheNearestTheAnchorFirst() throws {
    let edges = [
      ("1 1 0 0", "2000-10-29T01:59:59+01:00[Europe/London]"),
      ("1 1 0 1", "2000-10-29T01:00:01Z[Europe/London]"),
      ("1 1 0 2", "2000-10-29T01:00+01:00[Europe/London]"),
      ("1 1 0 3", "2000-10-29T02:00Z[Europe/London]"),
      ("1 1 1 0", "2001-03-25T00:59:59Z[Europe/London]"),
      ("1 1 1 1", "2001-03-25T02:00:01+01:00[Europe/London]"),
    ]
    for (choices, text) in edges {
      #expect(try replayed(zoned, "0 0 0 0 " + choices).value.description == text)
    }
  }

  /// So a failure at an edge is ordered by its value, not by how it was found (decision 80).
  @Test func everyEdgeKeepsItsPlainChoices() throws {
    let source = Source.spanned(try Choices(parsing: "0 0 0 0 1 1 0 0").choices)
    let edge = source.draw(zoned)
    let plain = try #require(source.typed.plain)
    #expect(try replayed(zoned, Choices(plain).text).value == edge)
    // An hour on from the change reads as an hour before it does: the later offset is a choice.
    let later = Source.spanned(try Choices(parsing: "0 0 0 0 1 1 0 1").choices)
    let repeated = later.draw(zoned)
    let choices = try #require(later.typed.plain)
    #expect(choices.last?.value == 1)
    #expect(try replayed(zoned, Choices(choices).text).value == repeated)
  }

  @Test func onAGridOrInARangeWithNoChangeThereAreNoEdges() throws {
    let london = try #require(TimeZone(identifier: "Europe/London"))
    let grid = dateTimes().every(.seconds(3_600)).inZones(zones()).transitions.of(london)
    #expect(grid.isRegion && grid.edges.isEmpty)
    let june = try dateTimes().atLeast(moment("2001-06-01T00:00:00Z"))
      .atMost(moment("2001-06-30T00:00:00Z")).inZones(elements(london))
    #expect(june.transitions.of(london).edges.isEmpty)
    // The zone's choice of one, then the wall time placed: no choice of an edge.
    let drawn = try replayed(june, "")
    #expect(drawn.value.description == "2001-06-01T00:00+01:00[Europe/London]")
    #expect(drawn.choices == "0/0 0/29 0/86399 0/1 0/0")
  }

  /// A domain with no values is refused before it draws, so has no range to find changes in.
  @Test func aRefusedRangeHasNoEdges() throws {
    let london = try #require(TimeZone(identifier: "Europe/London"))
    let none = try dateTimes().atLeast(moment("2050-01-01T00:00:00Z"))
      .atMost(moment("2040-01-01T00:00:00Z")).inZones(zones())
    #expect(refusal(none) != nil && none.transitions.of(london).edges.isEmpty)
  }

  /// A change counts only where each of its edges is in the range, to the second.
  @Test func aChangesEdgesAreAllInTheRange() throws {
    let london = try #require(TimeZone(identifier: "Europe/London"))
    // The clocks went forward at 01:00 on 25 March 2001: a day before reads 01:00, a day after 02:00.
    let (first, last) = try (moment("2001-03-24T01:00:00Z"), moment("2001-03-26T02:00:00Z"))
    #expect(Transitions(in: first...last).of(london).edges == [try moment("2001-03-25T01:00:00Z")])
    #expect(Transitions(in: first + 1...last).of(london).edges.isEmpty)
    #expect(Transitions(in: first...last - 1).of(london).edges.isEmpty)
  }

  /// In October 1968 Britain's summer time became its standard time: Foundation gives that moment,
  /// though no clock moved. The next to change the offset was in 1971.
  @Test func aChangeOfNameAloneIsNoChangeOfOffset() throws {
    let london = try #require(TimeZone(identifier: "Europe/London"))
    let summer = try moment("1968-07-01T00:00:00Z")
    #expect(
      try london.nextDaylightSavingTimeTransition(after: summer) == moment("1968-10-26T23:00:00Z"))
    #expect(try london.changesOffset(after: summer) == moment("1971-10-31T02:00:00Z"))
  }

  /// Finding a zone's changes reads two centuries of its rules, so it's done once.
  @Test func aZonesChangesAreFoundOnce() throws {
    let london = try #require(TimeZone(identifier: "Europe/London"))
    let transitions = zoned.transitions
    #expect(transitions.of(london) === transitions.of(london))
  }

  @Test func aboutOneInFiveInARegionIsAnEdge() {
    let zoned = zoned  // One domain, so each zone's changes are found once.
    var (regions, edges) = (0, 0)
    for seed in UInt64(0)..<3_000 {
      let source = Source.random(seed)
      _ = source.draw(zoned)
      guard source.drewRegionZone else { continue }
      regions += 1
      // Whether it's an edge is the choice after the zone's, 1/1, then which change, and how far.
      let choices = source.choices.choices
      edges += choices.count > 6 && choices[choices.count - 3] == Choice(value: 1, bound: 1) ? 1 : 0
    }
    #expect((0.17..<0.23).contains(Double(edges) / Double(regions)), "\(edges) of \(regions)")
  }
}

@Suite struct ZonesReportTests {
  private func london() async -> [String] {
    await reported { reporting in
      await forAll(zoned).seed(1).check(reporting: reporting) { at in
        try #require(!at.description.contains("[Europe/London]"))
      }
    }
  }

  @Test func aFailureInARegionNamesTheTzDatabase() async {
    let issues = await london()
    #expect(issues.first?.contains("tzdb:\n    \(tzdb)\n") == true, "\(issues)")
    let fixed = await reported { reporting in
      await forAll(dateTimes().inZones(offsets())).seed(1).check(reporting: reporting) { _ in
        try #require(Bool(false))
      }
    }
    #expect(fixed.first?.contains("tzdb") == false)
  }

  @Test func aCounterexampleSavedUnderAnotherTzDatabaseSaysSo() {
    #expect(otherTzdb("2026a", now: "2026a") == nil)
    #expect(
      otherTzdb("2026a", now: "2026e")
        == "saved under tzdb 2026a, replayed under 2026e: a zone's rules may have changed, and with "
        + "them the value its choices draw")
  }

  /// Its file names the tz database it was saved under, which another run's may not be.
  @Test func aSavedCounterexampleRemembersItsTzDatabase() async throws {
    let package = try Package()
    func failing() async -> [String] {
      await reported { reporting in
        await forAll(zoned).seed(1).check(
          reporting: reporting, keeping: package.origin, launch: [:]
        ) { at in try #require(!at.description.contains("[Europe/London]")) }
      }
    }
    _ = await failing()
    let folder = package.dir.appendingPathComponent("counterexamples")
    let file = try #require(Store.texts(in: folder).only)
    let text = try #require(contents(file))
    #expect(text.contains(tzdb))
    let same = await failing()
    #expect(same.only?.contains("on its saved counterexample") == true)
    #expect(same.only?.contains("saved under") == false)
    try written(text.replacingOccurrences(of: tzdb, with: "2001a"), to: file)
    let other = await failing()
    #expect(other.only?.contains("saved under tzdb 2001a, replayed under \(tzdb)") == true)
  }
}
