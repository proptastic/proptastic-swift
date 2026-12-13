import Testing

@testable import Proptastic

/// Each class as Java's `CalendarEdges` prints it: its size, the sum of each member's day number
/// times its place from 1, so the order counts, and its first six members.
private func classes(_ days: AllowedDays) -> [String] {
  CalendarEdges.of(days, anchor: anchorDay).map { members in
    let sum = members.enumerated().reduce(Int64(0)) { sum, member in
      sum + Int64(member.offset + 1) * member.element.number
    }
    let first = members.prefix(6).map(\.description).joined(separator: " ")
    return "\(members.count) \(sum) \(first)"
  }
}

/// `first` to `last`, every day.
private func every(_ first: Day, _ last: Day) -> AllowedDays {
  .every(first: first, last: last)
}

/// The day `day` of `month` in `year`.
private func on(_ year: Int64, _ month: Int64, _ day: Int64) -> Day {
  Day(year: year, month: month, day: day)
}

@Suite struct CalendarEdgesTests {
  /// The edges Java's edition finds for the same days, printed by it: each class's size, its
  /// members' weighted sum, and its first six.
  @Test func theEdgeClassesAreJavasEditions() {
    #expect(
      classes(every(earliestDay, latestDay)) == [
        "2 -3288 2100-12-31 1900-01-01",
        "151 124082017 2000-02-29 2004-02-29 1996-02-29 2008-02-29 1992-02-29 2012-02-29",
        "49 13431150 2000-12-31 2004-12-31 1996-12-31 2008-12-31 1992-12-31 2012-12-31",
        "5878 190091766080 2000-02-29 2004-02-29 1996-02-29 2008-02-29 1992-02-29 2012-02-29",
        "288 504712092 1999-01-04 1999-01-03 1999-01-02 1999-01-01 1998-12-31 1998-12-30",
        "804 3567784146 2000-12-31 2001-03-31 2000-09-30 2001-06-30 2000-06-30 2001-09-30",
        "11 1308602 1970-01-01 1969-12-31 2038-01-19 2038-01-20 1999-08-22 1999-08-21",
      ])
  }

  @Test func weekdaysAddTheBusinessClassesAsJavasEditionDoes() {
    let weekdays = AllowedDays.listing(earliestDay, latestDay) { day in day.weekday < 5 }
    #expect(
      classes(weekdays) == [
        "2 -3288 2100-12-31 1900-01-01",
        "108 62178340 2000-02-29 1996-02-29 2008-02-29 2012-02-29 1988-02-29 2016-02-29",
        "35 7996311 2004-12-31 1996-12-31 2008-12-31 1992-12-31 2012-12-31 1984-12-31",
        "4200 97025026117 2000-02-29 1996-02-29 2008-02-29 2012-02-29 1988-02-29 2016-02-29",
        "216 284200039 1999-01-04 1999-01-01 1998-12-31 1998-12-30 1998-12-29 1998-12-28",
        "575 1917514856 2000-06-30 2000-03-31 2001-12-31 1999-12-31 1999-09-30 1999-06-30",
        "5 294702 1970-01-01 1969-12-31 2038-01-19 2038-01-20 2036-02-07",
        "4824 127455918806 2000-02-29 1996-02-29 2008-02-29 2012-02-29 1988-02-29 2016-02-29",
        "20974 2410573351578 2008-02-29 1988-02-29 2016-02-29 1980-02-29 2036-02-29 1960-02-29",
        "23040 2907697900221 2000-02-29 1996-02-29 2008-02-29 2012-02-29 1988-02-29 2016-02-29",
      ])
    let year = AllowedDays.listing(on(2026, 1, 1), on(2026, 12, 31)) { day in day.weekday < 5 }
    #expect(
      classes(year) == [
        "2 62090 2026-01-01 2026-12-31",
        "21 4786650 2026-01-29 2026-01-30 2026-03-30 2026-03-31 2026-04-29 2026-04-30",
        "4 208170 2026-12-28 2026-12-29 2026-12-30 2026-12-31",
        "4 207261 2026-03-31 2026-06-30 2026-09-30 2026-12-31",
        "24 6208171 2026-01-01 2026-01-30 2026-02-02 2026-02-27 2026-03-02 2026-03-31",
        "104 112995142 2026-01-02 2026-01-05 2026-01-09 2026-01-12 2026-01-16 2026-01-19",
        "113 133288076 2026-01-01 2026-01-02 2026-01-08 2026-01-09 2026-01-15 2026-01-16",
      ])
  }

  /// Decision 161: class 7's four days where 32-bit seconds turn keep their places, nearest the
  /// anchor first, and the seven where counters rolled over come after them.
  @Test func class7KeepsItsFourDaysFirstThenTheRollovers() {
    let counters = CalendarEdges.of(every(earliestDay, latestDay), anchor: anchorDay)[6]
    #expect(
      counters.map(\.description) == [
        "1970-01-01", "1969-12-31", "2038-01-19", "2038-01-20", "1999-08-22", "1999-08-21",
        "2019-04-06", "2019-04-07", "2036-02-07", "2038-11-20", "2038-11-21",
      ])
    let later = CalendarEdges.of(every(on(2000, 1, 1), latestDay), anchor: anchorDay)[6]
    #expect(
      later.map(\.description) == [
        "2038-01-19", "2038-01-20", "2019-04-06", "2019-04-07", "2036-02-07", "2038-11-20",
        "2038-11-21",
      ])
  }

  /// Ranges whose edges leave classes out, or look only at the years around the anchor.
  @Test func aRangesEdgesAreJavasEditionsWhereItHasThem() {
    #expect(
      classes(every(on(2026, 3, 1), on(2026, 3, 31))) == [
        "2 61599 2026-03-01 2026-03-31",
        "3 123254 2026-03-29 2026-03-30 2026-03-31",
        "1 20543 2026-03-31",
      ])
    let later = on(2200, 1, 1)
    #expect(
      classes(every(later, later.plus(73_413))) == [
        "2 398844 2200-01-01 2400-12-31",
        "151 1464117539 2204-02-29 2208-02-29 2212-02-29 2216-02-29 2220-02-29 2224-02-29",
        "49 163764675 2204-12-31 2208-12-31 2212-12-31 2216-12-31 2220-12-31 2224-12-31",
        "5878 2293991728786 2204-02-29 2208-02-29 2212-02-29 2216-02-29 2220-02-29 2224-02-29",
        "288 5536406480 2201-12-28 2201-12-29 2201-12-30 2201-12-31 2202-01-01 2202-01-02",
        "804 43032616071 2200-03-31 2200-06-30 2200-09-30 2200-12-31 2201-03-31 2201-06-30",
      ])
    #expect(
      classes(every(anchorDay, on(2001, 12, 31))) == [
        "2 34697 2001-01-01 2001-12-31",
        "29 5039633 2001-01-29 2001-01-30 2001-01-31 2001-03-29 2001-03-30 2001-03-31",
        "4 116860 2001-12-28 2001-12-29 2001-12-30 2001-12-31",
        "4 115951 2001-03-31 2001-06-30 2001-09-30 2001-12-31",
      ])
  }

  @Test func aWideRangeLooksAtTheYearsAroundTheAnchor() {
    #expect(
      classes(every(on(1500, 1, 1), on(2600, 12, 31))) == [
        "2 289270 1500-01-01 2600-12-31",
        "297 521896830 2000-02-29 2004-02-29 1996-02-29 2008-02-29 1992-02-29 2012-02-29",
        "97 52060290 2000-12-31 2004-12-31 1996-12-31 2008-12-31 1992-12-31 2012-12-31",
        "11726 806145990150 2000-02-29 2004-02-29 1996-02-29 2008-02-29 1992-02-29 2012-02-29",
        "576 2016012756 1999-01-04 1999-01-03 1999-01-02 1999-01-01 1998-12-31 1998-12-30",
        "1604 15129688839 2000-12-31 2001-03-31 2000-09-30 2001-06-30 2000-06-30 2001-09-30",
        "11 1308602 1970-01-01 1969-12-31 2038-01-19 2038-01-20 1999-08-22 1999-08-21",
      ])
  }

  @Test func mondaysHaveTheirOwnEdges() {
    let mondays = AllowedDays.listing(on(2020, 1, 1), on(2021, 12, 31)) { day in day.weekday == 0 }
    #expect(
      classes(mondays) == [
        "2 56243 2020-01-06 2021-12-27",
        "8 675140 2020-03-30 2020-06-29 2020-08-31 2020-11-30 2021-03-29 2021-05-31",
        "2 55886 2020-12-28 2021-01-04",
        "48 22045219 2020-01-06 2020-01-27 2020-02-03 2020-02-24 2020-03-02 2020-03-30",
        "104 102362260 2020-01-06 2020-01-13 2020-01-20 2020-01-27 2020-02-03 2020-02-10",
        "103 100387508 2020-01-06 2020-01-13 2020-01-20 2020-01-27 2020-02-03 2020-02-10",
      ])
  }

  /// Januaries only: a month's last allowed day is followed by the next year's first, in a month
  /// of the same number.
  @Test func aMonthEndsWhereTheNextAllowedDayIsAnotherYears() {
    let januaries = [2001, 2002].flatMap { year in
      (1...31).map { day in on(Int64(year), 1, Int64(day)) }
    }
    let monthEnds = CalendarEdges.business(januaries)[0]
    #expect(monthEnds == [on(2001, 1, 1), on(2001, 1, 31), on(2002, 1, 1), on(2002, 1, 31)])
  }

  /// A day whose next day is the last allowed, in the next month, settles across the month's end.
  @Test func aDaySettlingIntoTheNextMonthOnTheLastDayIsAnEdge() {
    let january = AllowedDays.listing(on(2026, 1, 1), on(2026, 2, 1)) { _ in true }
    #expect(
      CalendarEdges.of(january, anchor: anchorDay).last == [on(2026, 1, 30), on(2026, 1, 31)])
  }
}
