// "Dates and times": the leap day found, what `dates()` draws, and a desk's business calendar
// checked on business days drawn by construction.
import Desk
import Foundation
import Proptastic
import ProptasticSerials
import Testing

// snippet: holidays
/// The desk's holidays in 2025: a fixed past year, which can't go stale.
let holidays2025: Set<Date> = [
  day(2025, 1, 1),
  day(2025, 1, 20),
  day(2025, 2, 17),
  day(2025, 5, 26),
  day(2025, 6, 19),
  day(2025, 7, 4),
  day(2025, 9, 1),
  day(2025, 10, 13),
  day(2025, 11, 11),
  day(2025, 11, 27),
  day(2025, 12, 25),
]

let desk = BusinessCalendar(
  weekend: [.saturday, .sunday], holidays: holidays2025)
// end snippet

// snippet: days-in-2025
func daysIn2025() -> Dates {
  let first = day(2025, 1, 1)
  let last = day(2025, 12, 31)
  return dates().atLeast(first).atMost(last)
}

func businessDays() -> Dates {
  daysIn2025().excluding(.saturday, .sunday).excluding(holidays2025)
}
// end snippet

// snippet: stopwatch
/// Times a run by adding up the clock's ticks.
func elapsed(_ ticks: [Duration]) -> Duration {
  var now = Duration.zero
  for tick in ticks {
    now += tick
  }
  return now
}
// end snippet

// snippet: an-hour-later
/// The reminder for a meeting: an hour after it starts, on the wall clock.
func anHourLater(_ start: ZonedDateTime) -> Date? {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = start.zone
  let fields: Set<Calendar.Component> = [
    .year, .month, .day, .hour, .minute, .second, .nanosecond,
  ]
  var wall = calendar.dateComponents(fields, from: start.date)
  wall.hour = wall.hour.map { hour in hour + 1 }
  return calendar.date(from: wall)
}
// end snippet

// snippet: serial-round-trip
func toTheMillisecond() -> some Domain<Date> {
  dateTimes().atLeast(day(1904, 1, 1)).every(.milliseconds(1))
}

@Test func aCellsDateRoundTrips() async {
  let systems = elements(DateSystem.excel1900, .excel1904)
  await forAll(toTheMillisecond(), systems).check { time, system in
    let serial = toSerial(time, system)
    #expect(fromSerial(serial, system) == time)
  }
}
// end snippet

@Suite struct DatesTests {
  // snippet: adjusting
  @Test func anAdjustedDayIsABusinessDayInItsMonth() async {
    await forAll(daysIn2025()).check { day in
      let adjusted = desk.modifiedFollowing(day)

      #expect(desk.isBusinessDay(adjusted))
      #expect(day.month == adjusted.month)
      #expect(desk.modifiedFollowing(adjusted) == adjusted)
    }
  }
  // end snippet

  // snippet: counting
  @Test func countingAndSteppingAgree() async {
    let steps = integers().atLeast(-20).atMost(20)
    await forAll(businessDays(), steps).check { day, steps in
      let later = desk.plusBusinessDays(day, steps)

      #expect(desk.businessDaysBetween(day, later) == steps)
      #expect(desk.businessDaysBetween(later, day) == -steps)
    }
  }

  @Test func steppingFurtherNeverLandsSooner() async {
    let steps = integers().atLeast(0).atMost(20)
    await forAll(businessDays(), steps, steps).check { day, some, more in
      let sooner = desk.plusBusinessDays(day, some)
      let later = desk.plusBusinessDays(day, some + more)

      #expect(later >= sooner)
    }
  }
  // end snippet

  // snippet: settlement
  func settle(_ trade: Date) -> Date {
    desk.plusBusinessDays(trade, 1)
  }

  @Test func aTradeSettlesOnTheNextBusinessDay() async {
    await forAll(businessDays().atLeast(day(2025, 5, 28))).check { trade in
      let settles = settle(trade)

      #expect(desk.isBusinessDay(settles))
      #expect(desk.businessDaysBetween(trade, settles) == 1)
    }
  }
  // end snippet

  /// The fix the page gives: a year on by the calendar, which gives 28 February.
  @Test func aYearOnByTheCalendarIsValid() async {
    await forAll(dates()).tries(1_000).check { issued in
      let expires = issued.plus(1, .year)
      #expect(utc.component(.year, from: expires) == utc.component(.year, from: issued) + 1)
    }
    #expect(day(2000, 2, 29).plus(1, .year) == day(2001, 2, 28))
  }

  /// The page's other words: a bounded date, days left out by a closure, and a time on a grid.
  @Test func theOtherWordsDrawAsThePageSays() async {
    await forAll(dates().atLeast(day(2026, 1, 1))).check { drawn in
      #expect(drawn >= day(2026, 1, 1))
    }
    let open = daysIn2025().excluding { day in holidays2025.contains(day) }
    await forAll(open).check { drawn in #expect(!holidays2025.contains(drawn)) }
    await forAll(times().every(.seconds(15 * 60))).check { time in
      let seconds = Int(time.timeIntervalSinceReferenceDate)
      #expect(seconds % (15 * 60) == 0)
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct DatesFailingTests {
  // snippet: a-year-on
  @Test func aCertificateIsValidForAYear() async {
    await forAll(dates()).tries(1_000).check { issued in
      let expires = validTo(issued)
      #expect(expires == issued.plus(1, .year))
    }
  }
  // end snippet

  // snippet: plus-months
  @Test func aMonthOnAndBackIsTheSameDay() async {
    await forAll(dates()).check { day in
      let back = day.plus(1, .month).plus(-1, .month)
      #expect(day == back)
    }
  }
  // end snippet

  // snippet: there-and-back
  @Test func steppingThereAndBackReturns() async {
    let weekends = daysIn2025().on(.saturday, .sunday)
    let steps = integers().atLeast(1).atMost(5)
    await forAll(weekends, steps).check { day, steps in
      let there = desk.plusBusinessDays(day, steps)
      #expect(desk.plusBusinessDays(there, -steps) == day)
    }
  }
  // end snippet

  // snippet: clock-backwards
  @Test func aRunNeverTakesLessThanNothing() async {
    let ticks = durations().atLeast(.seconds(-1)).atMost(.seconds(1))
    await forAll(lists(ticks).ofSize(atMost: 10)).check { readings in
      let took = elapsed(readings)
      #expect(took >= .zero, "took \(took)")
    }
  }
  // end snippet

  // snippet: an-hour-later-test
  @Test func aReminderComesAnHourAfterTheStart() async {
    await forAll(dateTimes().inZones(zones())).check { start in
      let reminder = try #require(anHourLater(start))
      // A Date is a Double of seconds, so to the second.
      let waited = reminder.timeIntervalSince(start.date).rounded()
      #expect(waited == 60 * 60)
    }
  }
  // end snippet

  // snippet: importing-cells
  @Test func anImportedCellExportsAsItWas() async {
    await forAll(dates().inSerials(.excel1900)).tries(1_000).check { serial in
      let day = importDate(serial)
      #expect(exportDate(day) == serial)
    }
  }
  // end snippet

  // snippet: serial-nanoseconds
  @Test func aCellsDateRoundTripsToTheNanosecond() async {
    let first = day(1904, 1, 1)
    await forAll(dateTimes().atLeast(first)).check { time in
      let serial = toSerial(time, .excel1900)
      #expect(fromSerial(serial, .excel1900) == time)
    }
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
