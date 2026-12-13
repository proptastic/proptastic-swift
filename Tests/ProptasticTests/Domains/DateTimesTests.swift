import Foundation
import Testing

@testable import Proptastic

/// The date-time `seconds` after midnight on the day `day` of `month` in `year`, in UTC.
private func moment(_ year: Int64, _ month: Int64, _ day: Int64, _ seconds: Double = 0) -> Date {
  Day(year: year, month: month, day: day).date.addingTimeInterval(seconds)
}

/// The date-times `domain` draws from each of `choices`, as text.
private func drawn(_ domain: DateTimes, _ choices: String...) throws -> [String] {
  try choices.map { text in
    let value = try replayed(domain, text).value
    return DateTime(nearest: value)?.description ?? "\(value)"
  }
}

@Suite struct DateTimesTests {
  @Test func aDateTimeIsADayThenATimeInUTCTheAnchorFirst() throws {
    #expect(
      try replayed(dateTimes(), "") == (
        Date(timeIntervalSinceReferenceDate: 0), "0/0 0/73413 0/86399 0/1"
      ))
    #expect(
      try drawn(instants(), "0 1 3600", "1 1 0 5") == ["2001-01-02T01:00", "2000-02-29T00:00:05"])
    #expect(dateTimes().written.said == "dateTimes()" && instants().written.said == "instants()")
  }

  @Test func eachBoundHoldsAsADateHoldsIt() throws {
    let noon = moment(2026, 3, 1, 12 * 3_600)
    #expect(try replayed(dateTimes().atLeast(noon), "").value == noon)
    #expect(try replayed(dateTimes().atMost(noon), "1 0 0 \(UInt64.max)").value == noon)
    #expect(try replayed(dateTimes().greaterThan(noon), "").value > noon)
    #expect(
      try replayed(dateTimes().lessThan(noon), "1 0 0 \(UInt64.max) 1 \(UInt64.max)").value < noon)
    #expect(dateTimes().atLeast(noon).written.said == "dateTimes().atLeast(2026-03-01T12:00)")
    let late = moment(2090, 6, 1, 7.25)
    for bounded in [
      instants().greaterThan(late), instants().atLeast(late.addingTimeInterval(1e-6)),
    ] {
      #expect(sampled(bounded, seed: 3, count: 300).allSatisfy { at in at > late })
      #expect(try replayed(bounded, "").value > late)
    }
    let early = moment(1910, 6, 1, 7.25)
    for bounded in [instants().lessThan(early), instants().atMost(early.addingTimeInterval(-1e-6))]
    {
      #expect(sampled(bounded, seed: 3, count: 300).allSatisfy { at in at < early })
      #expect(try replayed(bounded, "").value < early)
    }
  }

  @Test func aStepKeepsTimesOnItsGrid() throws {
    let hourly = dateTimes().every(.seconds(3_600))
    #expect(
      sampled(hourly, seed: 5, count: 300).allSatisfy { at in
        at.timeIntervalSince1970.truncatingRemainder(dividingBy: 3_600) == 0
      })
    #expect(hourly.written.said == "dateTimes().every(.seconds(3600))")
    #expect(try drawn(hourly.atLeast(moment(2026, 3, 1, 10.5 * 3_600)), "") == ["2026-03-01T11:00"])
  }

  @Test func aDomainWithNoDateTimeIsRefused() {
    #expect(
      refusal(dateTimes().atLeast(moment(2026, 3, 2)).atMost(moment(2026, 3, 1)))?.contains(
        "2026-03-02T00:00 is after 2026-03-01T00:00") == true)
    #expect(refusal(dateTimes().every(.seconds(7)))?.hasSuffix(".seconds(7) doesn't") == true)
    let far = Date(timeIntervalSince1970: -1e18)
    #expect(
      refusal(instants().atMost(far))
        == "proptastic: instants().atMost(\(far)) has no values, because \(far) is past the dates it draws, -999999999-01-01 to +999999999-12-31."
    )
    #expect(
      refusal(instants().atMost(far).atLeast(moment(2026, 1, 1))) == refusal(instants().atMost(far))
    )
    #expect(
      refusal(dateTimes().every(.seconds(7)).atLeast(moment(2026, 1, 1)))
        == refusal(dateTimes().every(.seconds(7))))
  }

  /// Near 2001 a `Date` holds less than a nanosecond, so the nanosecond nearest a bound can be
  /// past it: the bound moves in until its `Date` holds to it.
  @Test func aBoundBetweenNanosecondsMovesIn() throws {
    let low = Date(timeIntervalSinceReferenceDate: 0.123_456_789_123_4)
    #expect(try replayed(dateTimes().atLeast(low), "").value >= low)
    let high = Date(timeIntervalSinceReferenceDate: 0.123_456_788_6)
    let last = "0 0 \(UInt64.max) 1 \(UInt64.max)"
    #expect(try replayed(dateTimes().atMost(high), last).value <= high)
  }
}
