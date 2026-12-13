import Foundation
import Testing

@testable import Proptastic

/// The time `seconds` and `nanos` after midnight, on Foundation's reference day.
private func time(_ seconds: UInt64, _ nanos: UInt64 = 0) -> Date {
  TimeOfDay(nanos: seconds * nanosPerSecond + nanos).date
}

/// The times of day `domain` draws from each of `choices`, as text.
private func drawn(_ domain: some Domain<Date>, _ choices: String...) throws -> [String] {
  try choices.map { text in
    let value = try replayed(domain, text).value
    return DateTime(nearest: value)?.description ?? "\(value)"
  }
}

@Suite struct TimesTests {
  @Test func aTimeIsADateOnTheReferenceDayMidnightFirst() throws {
    #expect(
      try replayed(times(), "") == (Date(timeIntervalSinceReferenceDate: 0), "0/0 0/86399 0/1"))
    #expect(
      try drawn(times(), "0 3600", "0 1 1 5", "1 11", "1 3")
        == [
          "2001-01-01T01:00", "2001-01-01T00:00:01.000000005", "2001-01-01T23:59:59.999999999",
          "2001-01-01T00:59:59",
        ])
  }

  @Test func boundsAreReadAsTheirTimesOfDayInUTC() throws {
    let nineThirty = Date(timeIntervalSince1970: 86_400 * 3 + 9.5 * 3_600)
    #expect(
      try drawn(times().atLeast(nineThirty), "0 0", "1 0") == [
        "2001-01-01T09:30", "2001-01-01T11:59:59",
      ])
    #expect(
      try drawn(
        times().atMost(nineThirty), "0 max".replacingOccurrences(of: "max", with: "\(UInt64.max)"))
        == ["2001-01-01T09:30"])
    #expect(try drawn(times().greaterThan(nineThirty), "0 0") == ["2001-01-01T09:30:00.000000001"])
    let last = "0 \(UInt64.max) 1 \(UInt64.max)"
    #expect(try drawn(times().lessThan(nineThirty), last) == ["2001-01-01T09:29:59.999999999"])
    #expect(times().atLeast(nineThirty).written.said == "times().atLeast(09:30)")
  }

  @Test func theEdgesAreThoseInRangeAndOnTheGrid() {
    #expect(times().edges.count == 12)
    #expect(
      times().atLeast(time(1)).atMost(time(86_399)).edges.map(\.description) == [
        "00:59:59", "11:59:59", "12:00", "12:59:59", "13:00", "23:59:59",
      ])
    #expect(times().every(.seconds(3_600)).edges.map(\.description) == ["00:00", "12:00", "13:00"])
    #expect(times().every(.seconds(3_600)).written.said == "times().every(.seconds(3600))")
    #expect(times().atLeast(time(1)).atMost(time(2)).edges.isEmpty)
  }

  @Test func aDomainWithNoTimeIsRefused() {
    #expect(
      refusal(times().atLeast(time(2)).atMost(time(1)))?.contains("00:00:02 is after 00:00:01")
        == true)
    #expect(
      refusal(times().greaterThan(time(86_399, 999_999_999))) == """
        proptastic: times().greaterThan(23:59:59.999999999) has no values, because no time of day \
        is later than 23:59:59.999999999.
        """)
    #expect(
      refusal(times().lessThan(time(0)))?.hasSuffix("no time of day is sooner than 00:00.") == true)
    #expect(refusal(times().every(.seconds(7)))?.hasSuffix(".seconds(7) doesn't") == true)
    #expect(
      refusal(times().every(.seconds(7)).atLeast(time(2)).atMost(time(1)))?.contains(
        "divides a day") == true)
    #expect(refusal(times().atLeast(Date(timeIntervalSince1970: 1e18))) != nil)
    #expect(refusal(times().every(.milliseconds(250))) == nil)
  }

  @Test func aRangeWithNoEdgeDrawsNoEdgeFlag() throws {
    #expect(try replayed(times().atLeast(time(1)).atMost(time(2)), "").choices == "0/1 0/1")
    #expect(try replayed(times(), "1 99") == (time(86_399, 999_999_999), "1/1 11/11"))
  }
}
