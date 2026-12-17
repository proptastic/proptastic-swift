import Foundation
import Testing

@testable import Proptastic

/// The midnight in UTC of the day `day` of `month` in `year`.
private func date(_ year: Int64, _ month: Int64, _ day: Int64) -> Date {
  Day(year: year, month: month, day: day).date
}

/// The days `domain` draws from each of `choices`, as text.
private func drawn(_ domain: Dates, _ choices: String...) throws -> [String] {
  try choices.map { text in
    let value = try replayed(domain, text).value
    return Day(date: value)?.description ?? "\(value)"
  }
}

@Suite struct DatesTests {
  @Test func aDateIsItsDaysMidnightInUTCTheAnchorFirst() throws {
    #expect(try replayed(dates(), "") == (Date(timeIntervalSinceReferenceDate: 0), "0/0 0/73413"))
    #expect(
      try drawn(dates(), "0 1", "0 2", "1 1 0") == ["2001-01-02", "2000-12-31", "2000-02-29"])
  }

  @Test func boundsAreReadAsTheirDaysInUTC() throws {
    let noon = date(2026, 3, 4).addingTimeInterval(12 * 3_600)
    #expect(try drawn(dates().atLeast(noon), "", "1 0 0") == ["2026-03-04", "2026-03-04"])
    #expect(try drawn(dates().atMost(noon), "", "1 0 0") == ["2001-01-01", "2026-03-04"])
    #expect(try drawn(dates().greaterThan(noon), "") == ["2026-03-05"])
    #expect(try drawn(dates().lessThan(noon), "1 0 0") == ["2026-03-03"])
    let march = dates().atLeast(date(2026, 3, 1)).atMost(date(2026, 3, 31))
    #expect(try drawn(march, "", "0 30") == ["2026-03-01", "2026-03-31"])
  }

  @Test func weekdaysAreLeftOutOrKeptByIndex() throws {
    let weekdays = dates().excluding(.saturday, .sunday)
    #expect(try drawn(weekdays, "0 2") == ["2000-12-29"])
    #expect(weekdays.written.said == "dates().excluding(.saturday, .sunday)")
    let mondays = dates().on(.monday)
    #expect(try drawn(mondays, "", "0 1", "0 2") == ["2001-01-01", "2001-01-08", "2000-12-25"])
    #expect(mondays.written.said == "dates().on(.monday)")
    let utc = Calendar(identifier: .gregorian)
    let fridays = sampled(dates().on(.friday), seed: 7, count: 500).map { day in
      utc.dateComponents(in: TimeZone(secondsFromGMT: 0) ?? .current, from: day).weekday
    }
    #expect(fridays.allSatisfy { weekday in weekday == 6 })
  }

  @Test func datesAreLeftOutAsASetAsValuesOrByAFunction() throws {
    let holidays: Set = [date(2001, 1, 1), date(2001, 1, 2).addingTimeInterval(60)]
    #expect(try drawn(dates().excluding(holidays), "", "0 1") == ["2000-12-31", "2001-01-03"])
    let given = dates().excluding(date(2001, 1, 1), date(2000, 12, 31))
    #expect(try drawn(given, "", "0 1", "0 2") == ["2001-01-02", "2001-01-03", "2000-12-30"])
    #expect(given.written.said == "dates().excluding(…)")
    let firsts = dates().excluding { day in Day(date: day)?.civil.day == 1 }
    #expect(try drawn(firsts, "") == ["2000-12-31"])
  }

  @Test func refinementsFollowOneAnother() throws {
    let weekdays = dates().excluding(.saturday, .sunday).excluding(date(2001, 1, 1))
    #expect(try drawn(weekdays, "", "0 1") == ["2001-01-02", "2001-01-03"])
    let bounded = dates().on(.tuesday).atLeast(date(2026, 1, 1)).atMost(date(2026, 1, 31))
    #expect(try drawn(bounded, "", "1 0 1") == ["2026-01-06", "2026-01-27"])
  }

  @Test func aDomainWithNoDayIsRefusedInThePersonsWords() {
    let swapped = dates().atLeast(date(2026, 2, 1)).atMost(date(2026, 1, 1))
    #expect(
      refusal(swapped) == """
        proptastic: dates().atLeast(2026-02-01).atMost(2026-01-01) has no values, because \
        2026-02-01 is after 2026-01-01.
        Swap the bounds, or drop one.
        """)
    let weekend = dates().atLeast(date(2026, 12, 5)).atMost(date(2026, 12, 6)).on(.monday)
    #expect(
      refusal(weekend)?.hasSuffix("leaves no day to draw between 2026-12-05 and 2026-12-06") == true
    )
    #expect(refusal(swapped.on(.monday).atMost(date(2026, 3, 1))) == refusal(swapped))
    #expect(refusal(dates().atLeast(date(2026, 1, 1))) == nil)
  }

  @Test func aDatePastThoseDrawnIsRefused() {
    let far = Date(timeIntervalSince1970: 1e18)
    #expect(
      refusal(dates().atLeast(far)) == """
        proptastic: dates().atLeast(\(far)) has no values, because \(far) is past the dates it \
        draws, -999999999-01-01 to +999999999-12-31.
        """)
    #expect(refusal(dates().atLeast(far).atMost(date(2026, 1, 1))) == refusal(dates().atLeast(far)))
    #expect(refusal(dates().greaterThan(dayLimits.last.date))?.contains("is after") == true)
  }

  @Test func anEdgeShrinksOutOfItsClassToADayNearerTheAnchor() async {
    let utc = {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
      return calendar
    }()
    let issues = await reported { reporting in
      await forAll(dates()).seed(0x5eed).check(reporting: reporting) { day in
        let on = utc.date(byAdding: .month, value: 1, to: day) ?? day
        #expect(utc.date(byAdding: .month, value: -1, to: on) == day)
      }
    }
    // Drawn at a month end, it shrinks among the month ends, then past them to the day nearest
    // the anchor that fails, as a plain day: 2001-01-29, as Java and Rust shrink it.
    let shrunk = "shrunk counterexample: 2001-01-29T00:00:00Z\n"
    #expect(issues.only?.contains(shrunk) == true, "\(issues)")
  }
}
