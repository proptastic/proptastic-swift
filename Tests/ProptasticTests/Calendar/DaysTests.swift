import Testing

@testable import Proptastic

/// Weekends left out.
private func weekdays(_ day: Day) -> Bool { day.weekday >= 5 }

/// All but Mondays left out.
private func mondaysOnly(_ day: Day) -> Bool { day.weekday != 0 }

/// The days from `low` to `high` that `leaving` leaves, as `dates()` builds them.
private func days(_ low: Day? = nil, _ high: Day? = nil, _ leaving: [Leave] = []) throws(Refused)
  -> Days
{
  try Days(said: "dates()", low: low, high: high, leaving: leaving)
}

/// The day `day` of `month` in `year`.
private func on(_ year: Int64, _ month: Int64, _ day: Int64) -> Day {
  Day(year: year, month: month, day: day)
}

/// `days` as a domain, to replay and sample.
private func drawing(_ days: Days) -> Made<Day> {
  domain { source in days.draw(source) }
}

/// What `days` draws from each golden's choices is its day.
private func draws(_ days: Days, _ goldens: [(String, String)]) throws {
  for (choices, wanted) in goldens {
    #expect(try replayed(drawing(days), choices).value.description == wanted, "\(choices)")
  }
}

/// The first and last days `days` draws.
private func range(_ days: Days) -> [Day] {
  [days.days.first, days.days.last]
}

/// The reason the days from `low` to `high` that `leaving` leaves are refused.
private func refused(_ low: Day, _ high: Day, _ leaving: [Leave] = []) -> String? {
  do {
    _ = try days(low, high, leaving)
    return nil
  } catch {
    return error.reason
  }
}

private let far = "0 \(UInt64.max)"

@Suite struct DaysTests {
  /// What Java's `DateDomain` draws from each text's choices, printed by Java's edition: the edge
  /// flag, then an edge's class and member, or the offset from the anchor.
  @Test func aDayDrawsFromItsChoicesAsJavasEditionDoes() throws {
    try draws(
      days(),
      [
        ("", "2001-01-01"), ("0 1", "2001-01-02"), ("0 2", "2000-12-31"), ("0 3", "2001-01-03"),
        (far, "1900-01-01"), ("1 0 0", "2100-12-31"), ("1 0 1", "1900-01-01"),
        ("1 1 0", "2000-02-29"), ("1 1 2", "1996-02-29"), ("1 3 5", "2012-02-29"),
        ("1 6 3", "2038-01-20"), ("0 73412", "1900-01-02"), ("0 73413", "1900-01-01"),
      ])
  }

  /// The same, for a domain refined to weekdays, and bounded ones, inside the window and past it.
  @Test func aRefinedOrBoundedDayDrawsAsJavasEditionDoes() throws {
    try draws(
      days(nil, nil, [weekdays]),
      [
        ("", "2001-01-01"), ("0 1", "2001-01-02"), ("0 2", "2000-12-29"), ("1 7 0", "2000-02-29"),
        ("1 8 3", "1980-02-29"), ("1 9 1", "1996-02-29"), (far, "1900-01-01"),
      ])
    try draws(
      days(on(2026, 1, 1), on(2026, 12, 31)),
      [("", "2026-01-01"), ("0 1", "2026-01-02"), ("0 2", "2026-01-03"), ("1 0 1", "2026-12-31")])
    try draws(
      days(nil, on(1800, 1, 1)), [("", "1800-01-01"), ("0 1", "1799-12-31"), (far, "1599-01-02")])
    try draws(days(on(2200, 1, 1)), [("", "2200-01-01"), ("0 2", "2200-01-03")])
  }

  @Test func aDaysChoicesAreItsEdgeFlagThenItsOffsetOrItsClassAndMember() throws {
    #expect(try replayed(drawing(days()), "").choices == "0/0 0/73413")
    #expect(try replayed(drawing(days()), "1 1 2").choices == "1/1 1/6 2/150")
  }

  /// A bound not said is the window's end, or a window past the other bound, within the days a
  /// date domain draws.
  @Test func anUnsaidBoundIsTheWindowsOrAWindowPastTheOther() throws {
    #expect(try range(days()) == [earliestDay, latestDay])
    let after = on(2200, 1, 1)
    #expect(try range(days(after)) == [after, after.plus(73_413)])
    let before = on(1800, 1, 1)
    #expect(try range(days(nil, before)) == [before.plus(-73_413), before])
    let inside = on(2050, 1, 1)
    #expect(try range(days(inside)) == [inside, latestDay])
    #expect(try range(days(nil, inside)) == [earliestDay, inside])
    #expect(try range(days(latestDay)) == [latestDay, latestDay])
    #expect(try range(days(nil, earliestDay)) == [earliestDay, earliestDay])
    let late = dayLimits.last.plus(-9)
    #expect(try range(days(late)) == [late, dayLimits.last])
    let early = dayLimits.first.plus(9)
    #expect(try range(days(nil, early)) == [dayLimits.first, early])
  }

  /// A day nearest another among those left: either side of a run left out, the earlier of two as
  /// near, and the ends past the list.
  @Test func theNearestAllowedDayIsTheEarlierOfTwoAsNear() {
    let first = on(2026, 1, 1)
    let thursdays = AllowedDays.listing(first, first.plus(30)) { day in day.weekday == 3 }
    #expect(thursdays.count == 5)
    #expect(thursdays.nearest(first.plus(7)) == 1)
    #expect(thursdays.nearest(first.plus(3)) == 0)
    #expect(thursdays.nearest(first.plus(4)) == 1)
    #expect(thursdays.nearest(first.plus(-9)) == 0)
    #expect(thursdays.nearest(first.plus(99)) == 4)
    #expect(thursdays.nearest(first.plus(10)) == 1)
    #expect(thursdays.has(first.plus(14)) && !thursdays.has(first.plus(15)))
    let mondaysAndWednesdays = AllowedDays.listing(first, first.plus(30)) { day in
      [0, 2].contains(day.weekday)
    }
    let tuesday = on(2026, 1, 6)
    #expect(mondaysAndWednesdays.at(mondaysAndWednesdays.nearest(tuesday)) == tuesday.plus(-1))
    let every = AllowedDays.every(first: first, last: first.plus(30))
    #expect(every.nearest(first.plus(-5)) == 0)
    #expect(every.nearest(first.plus(45)) == 30)
    #expect(every.nearest(first.plus(12)) == 12)
    #expect(every.has(first) && every.has(first.plus(30)))
    #expect(!every.has(first.plus(31)) && !every.has(first.plus(-1)))
    #expect(every.first == first && every.last == first.plus(30))
  }

  @Test func aRangeWithNoDayOrTooManyToListIsRefused() throws {
    #expect(
      refused(on(2026, 2, 1), on(2026, 1, 1)) == """
        proptastic: dates() has no values, because 2026-02-01 is after 2026-01-01.
        Swap the bounds, or drop one.
        """)
    #expect(
      refused(earliestDay, earliestDay.plus(100_000), [weekdays])
        == "proptastic: dates() lists the days it draws from, but its range has more than "
        + "100,000: bound it within 100,000 days")
    #expect(
      try range(days(earliestDay, earliestDay.plus(99_999), [weekdays]))[1]
        <= earliestDay.plus(99_999))
    #expect(try range(days(earliestDay, earliestDay.plus(200_000)))[1] > earliestDay)
    #expect(
      refused(on(2026, 12, 5), on(2026, 12, 6), [weekdays])
        == "proptastic: dates() leaves no day to draw between 2026-12-05 and 2026-12-06")
  }

  @Test func aRangeLeavingOneDayDrawsIt() throws {
    let monday = try days(on(2026, 12, 5), on(2026, 12, 7), [weekdays])
    #expect(range(monday) == [on(2026, 12, 7), on(2026, 12, 7)])
  }

  /// Only Mondays, as `.on(.monday)` will leave them: a draw is always one.
  @Test func aRefinedDomainDrawsOnlyItsAllowedDays() throws {
    let mondays = try days(on(2020, 1, 1), on(2021, 12, 31), [mondaysOnly])
    #expect(sampled(drawing(mondays), seed: 1, count: 2_000).allSatisfy { day in day.weekday == 0 })
    #expect(range(mondays) == [on(2020, 1, 6), on(2021, 12, 27)])
    let both = try days(nil, nil, [weekdays, mondaysOnly])
    #expect(sampled(drawing(both), seed: 1, count: 2_000).allSatisfy { day in day.weekday == 0 })
  }
}
