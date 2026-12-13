/// A date domain's edges as rules, not fixed dates (decision 80, the contract's
/// `calendar.edgeClasses`): each class's members among the domain's days, nearest the anchor
/// first, any 29 February before the rest, and a class with none left out.
enum CalendarEdges {
  /// How many years around the anchor classes 2 to 7 look in, so a huge range stays quick.
  static let years: Int64 = 401

  /// Where 32-bit seconds turn: the epoch, and 2038-01-19T03:14:08Z.
  static let secondsTurn = [
    Day(year: 1969, month: 12, day: 31), Day(year: 1970, month: 1, day: 1),
    Day(year: 2038, month: 1, day: 19), Day(year: 2038, month: 1, day: 20),
  ]

  /// Where counters rolled over, or will, after `secondsTurn` in class 7 (decision 161): either
  /// side of GPS's week number rolling over from 1023 to 0, in 1999 and 2019; the day NTP's
  /// 32-bit seconds since 1900 run out; and either side of GPS's third rollover.
  static let rollovers = [
    Day(year: 1999, month: 8, day: 21), Day(year: 1999, month: 8, day: 22),
    Day(year: 2019, month: 4, day: 6), Day(year: 2019, month: 4, day: 7),
    Day(year: 2036, month: 2, day: 7), Day(year: 2038, month: 11, day: 20),
    Day(year: 2038, month: 11, day: 21),
  ]

  /// Each class that has a member among `days`, in the contract's order, its members nearest
  /// `anchor` first: the range's ends; the days around 29 February; a leap year's 366th day; the
  /// 29th to the 31st of a month; the ISO week-year's seam; quarter ends; where 32-bit seconds
  /// turn, then where other counters rolled over; and for listed days, each month's first and
  /// last allowed days, the days either side of a run of left-out days, and those whose next day
  /// or the day after is left out or in the next month.
  static func of(_ days: AllowedDays, anchor: Day) -> [[Day]] {
    let near = days.at(days.nearest(anchor)).civil.year
    let first = max(days.first.civil.year, near - years / 2)
    let last = min(days.last.civil.year, near + years / 2)
    let around = Array(first...last)
    var classes = [
      kept(days, [days.first, days.last]),
      kept(days, around.flatMap(leapDays)),
      kept(days, around.filter(isLeapYear).map { year in Day(year: year, month: 12, day: 31) }),
      kept(days, around.flatMap(monthEnds)),
      seams(days, around),
      kept(days, around.flatMap(quarterEnds)),
    ]
    if case .listed(let listed) = days {
      classes += business(listed)
    }
    var ordered = classes.map { members in leapDaysFirst(nearestFirst(members, anchor)) }
    // The rollovers come after the four days 32-bit seconds turn on, not among them, so a saved
    // choice in class 7 still decodes to the day it did.
    let counters =
      nearestFirst(kept(days, secondsTurn), anchor) + nearestFirst(kept(days, rollovers), anchor)
    ordered.insert(counters, at: 6)
    return ordered.filter { members in !members.isEmpty }
  }

  /// The days `each` gives that are among `days`, once each.
  static func kept(_ days: AllowedDays, _ each: [Day]) -> Set<Day> {
    Set(each.filter(days.has))
  }

  /// A leap year's 29 February and the days either side, and a century year's 28 February and 1
  /// March where it isn't leap, as 1900 and 2100 aren't: the years a leap-year rule gets wrong.
  static func leapDays(_ year: Int64) -> [Day] {
    if isLeapYear(year) {
      return [28, 29].map { day in Day(year: year, month: 2, day: day) }
        + [Day(year: year, month: 3, day: 1)]
    }
    guard year % 100 == 0 else { return [] }
    return [Day(year: year, month: 2, day: 28), Day(year: year, month: 3, day: 1)]
  }

  /// The 29th to the 31st of each month that has them, which adding a month clamps.
  static func monthEnds(_ year: Int64) -> [Day] {
    (1...12).flatMap { month in
      stride(from: 29, through: monthLength(year, month), by: 1).map { day in
        Day(year: year, month: month, day: day)
      }
    }
  }

  /// The last day of each quarter.
  static func quarterEnds(_ year: Int64) -> [Day] {
    [3, 6, 9, 12].map { month in Day(year: year, month: month, day: monthLength(year, month)) }
  }

  /// 28 December to 4 January around each year with an ISO week 53, where 1 January can be in
  /// the year before's last week; around every year if none has one.
  static func seams(_ days: AllowedDays, _ years: [Int64]) -> Set<Day> {
    let around = { (year: Int64) in
      (0..<8).map { day in Day(year: year, month: 12, day: 28).plus(day) }
    }
    let long = kept(days, years.filter(hasWeek53).flatMap(around))
    return long.isEmpty ? kept(days, years.flatMap(around)) : long
  }

  /// `members` nearest `anchor` first, the earlier of two as near: each by its place in that
  /// order, four for each day out from the anchor, less one before it and plus one after.
  static func nearestFirst(_ members: Set<Day>, _ anchor: Day) -> [Day] {
    let byPlace = Dictionary(
      uniqueKeysWithValues: members.map { day in
        let off = day.number - anchor.number
        return (4 * Int64(off.magnitude) + off.signum(), day)
      })
    return byPlace.keys.sorted().compactMap { place in byPlace[place] }
  }

  /// `members` with any 29 February first, each part still nearest the anchor first: a failure
  /// only leap days cause shrinks by lowering the member, and every member below a leap day is
  /// then one too, so it reaches the leap day nearest the anchor.
  static func leapDaysFirst(_ members: [Day]) -> [Day] {
    members.filter(\.isLeapDay) + members.filter { day in !day.isLeapDay }
  }
}
