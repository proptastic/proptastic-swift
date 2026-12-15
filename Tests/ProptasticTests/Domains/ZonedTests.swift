import Foundation
import Testing

@testable import Proptastic

/// The zone `identifier` names, which every platform's tz database has.
private func region(_ identifier: String) throws -> TimeZone {
  try #require(TimeZone(identifier: identifier))
}

/// The moment `seconds` after midnight on the day `day` of `month` in `year`, in UTC.
private func moment(_ year: Int64, _ month: Int64, _ day: Int64, _ seconds: Double = 0) -> Date {
  Day(year: year, month: month, day: day).date.addingTimeInterval(seconds)
}

/// Date-times at `wall` only, read in UTC, placed in `zone`.
private func only(_ wall: Date, in zone: TimeZone) -> InZones<Elements<TimeZone>> {
  dateTimes().atLeast(wall).atMost(wall).inZones(elements(zone))
}

@Suite struct ZonedTests {
  @Test func aDateTimeIsPlacedInAZoneDrawnAfterIt() throws {
    let anchor = try replayed(dateTimes().inZones(offsets()), "")
    #expect(anchor.choices == "0/0 0/73413 0/86399 0/1 0/0 0/2160")
    #expect(
      anchor.value == ZonedDateTime(date: Date(timeIntervalSinceReferenceDate: 0), zone: .gmt))
    #expect(anchor.value.description == "2001-01-01T00:00Z")
    let east = try replayed(dateTimes().inZones(offsets()), "0 0 3600 0 1 2").value
    #expect(east.description == "2001-01-01T01:00+05:30")
    #expect(east.date == Date(timeIntervalSinceReferenceDate: 3_600 - 19_800))
  }

  @Test func aRepeatedWallTimeTakesTheEarlierOffsetOrTheLaterAsAChoice() throws {
    let london = try region("Europe/London")
    let repeated = only(moment(2001, 10, 28, 5_400), in: london)
    let earlier = try replayed(repeated, "")
    #expect(earlier.value.description == "2001-10-28T01:30+01:00[Europe/London]")
    #expect(earlier.choices.hasSuffix(" 0/1"))
    let later = try replayed(repeated, "\(earlier.choices.dropLast(4)) 1")
    #expect(later.value.description == "2001-10-28T01:30Z[Europe/London]")
    #expect(later.value.date.timeIntervalSince(earlier.value.date) == 3_600)
  }

  @Test func aSkippedWallTimeMovesLaterByTheGap() throws {
    let london = try region("Europe/London")
    let skipped = try replayed(only(moment(2001, 3, 25, 5_400), in: london), "")
    #expect(skipped.value.description == "2001-03-25T02:30+01:00[Europe/London]")
    #expect(!skipped.choices.hasSuffix("0/1"))
    let plain = try replayed(only(moment(2001, 3, 26, 5_400), in: london), "").value
    #expect(plain.description == "2001-03-26T01:30+01:00[Europe/London]")
  }

  @Test func eachOffsetIsShownAsJavaTimeWritesIt() {
    #expect(offsetText(0) == "Z" && offsetText(19_800) == "+05:30")
    #expect(offsetText(-12_600) == "-03:30" && offsetText(-75) == "-00:01:15")
    #expect(offsetText(20_476) == "+05:41:16")
    let past = Date(timeIntervalSinceReferenceDate: 1e17)
    #expect(ZonedDateTime(date: past, zone: .gmt).description == past.description + "Z")
  }

  @Test func aPinBuildsTheMomentAndItsZone() throws {
    let fixed = try #require(TimeZone(secondsFromGMT: 19_800))
    #expect(
      Writer().source(ZonedDateTime(date: Date(timeIntervalSinceReferenceDate: 0), zone: fixed))?
        .flat
        == "ZonedDateTime(date: Date(timeIntervalSinceReferenceDate: 0.0), "
        + "zone: TimeZone(secondsFromGMT: 19800)!)")
    let london = ZonedDateTime(
      date: Date(timeIntervalSinceReferenceDate: 0), zone: try region("Europe/London"))
    #expect(
      Writer().source(london)?.flat
        == "ZonedDateTime(date: Date(timeIntervalSinceReferenceDate: 0.0), "
        + "zone: TimeZone(identifier: \"Europe/London\")!)")
  }

  /// Foundation gives the names `UTC` and `GMT` the zone of offset zero, equal to `offsets()`'s,
  /// so a zoned value in one is equal to, and shows as, one at that offset: `Z`, as Java shows
  /// `ZoneOffset.UTC`. Etc/UTC is a region, shown with its name as Java's `ZoneId` is.
  @Test func utcShowsAsTheOffsetZeroAndEtcUTCByItsName() throws {
    let anchor = Date(timeIntervalSinceReferenceDate: 0)
    let zero = ZonedDateTime(date: anchor, zone: try #require(TimeZone(secondsFromGMT: 0)))
    for name in ["UTC", "GMT"] {
      let named = ZonedDateTime(date: anchor, zone: try region(name))
      #expect(named == zero && named.description == "2001-01-01T00:00Z", "\(name)")
    }
    #expect(zero.description == "2001-01-01T00:00Z")
    let etc = ZonedDateTime(date: anchor, zone: try region("Etc/UTC"))
    #expect(etc != zero && etc.description == "2001-01-01T00:00Z[Etc/UTC]")
    let fixed = ZonedDateTime(date: anchor, zone: try #require(TimeZone(secondsFromGMT: 19_800)))
    #expect(fixed.description == "2001-01-01T05:30+05:30")
    let london = ZonedDateTime(date: anchor, zone: try region("Europe/London"))
    #expect(london.description == "2001-01-01T00:00Z[Europe/London]")
  }

  @Test func aRefusedRangeIsSaid() {
    let late = moment(2050, 1, 1)
    #expect(refusal(dateTimes().atLeast(late).atMost(moment(2040, 1, 1)).inZones(offsets())) != nil)
    #expect(refusal(dateTimes().inZones(offsets())) == nil)
  }
}
