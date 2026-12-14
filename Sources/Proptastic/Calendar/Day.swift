/// What a counterexample shrinks toward: Monday 1 January 2001, ISO week 2001-W01-1, in no leap
/// year and no century, and Foundation's reference date (the contract's `calendar.anchor`).
let anchorDay = Day(year: 2001, month: 1, day: 1)

/// The first day of the window an unbounded date is drawn from (`calendar.window.atLeast`).
let earliestDay = Day(year: 1900, month: 1, day: 1)

/// The last day of the window (`calendar.window.atMost`): 73,414 days after `earliestDay`,
/// counting both.
let latestDay = Day(year: 2100, month: 12, day: 31)

/// How often a date is one of its calendar edges: about one try in five (`calendar.edgeShare`).
package let calendarEdgeShare = 0.2

/// Days from 0000-03-01 to 1970-01-01, which the civil arithmetic counts from.
private let epochShift: Int64 = 719_468

/// Days in a 400-year era, which repeats.
private let era: Int64 = 146_097

/// A day, by how many days it is after 1 January 1970, in the proleptic Gregorian calendar: so a
/// `Date` read in UTC converts to one and back, and the arithmetic is on whole numbers.
package struct Day: Hashable, Comparable, CustomStringConvertible {
  /// Days after 1 January 1970, before it when negative.
  package let number: Int64

  /// The day `number` days after 1 January 1970.
  package init(_ number: Int64) {
    self.number = number
  }

  /// The day `day` of `month` in `year`, each in its range.
  package init(year: Int64, month: Int64, day: Int64) {
    let marchYear = month <= 2 ? year - 1 : year
    let eraOf = floorDivision(marchYear, 400)
    let yearOfEra = marchYear - eraOf * 400
    let fromMarch = (month + 9) % 12
    let dayOfYear = (153 * fromMarch + 2) / 5 + day - 1
    let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
    number = eraOf * era + dayOfEra - epochShift
  }

  /// Its year, month and day of the month.
  var civil: Civil {
    let shifted = number + epochShift
    let eraOf = floorDivision(shifted, era)
    let dayOfEra = shifted - eraOf * era
    let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
    let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
    let fromMarch = (5 * dayOfYear + 2) / 153
    let day = dayOfYear - (153 * fromMarch + 2) / 5 + 1
    let month = fromMarch < 10 ? fromMarch + 3 : fromMarch - 9
    let year = yearOfEra + eraOf * 400 + (month <= 2 ? 1 : 0)
    return Civil(year: year, month: month, day: day)
  }

  /// Its day of the week, Monday 0 to Sunday 6, as ISO 8601 counts from Monday.
  var weekday: Int64 {
    // 1 January 1970 was a Thursday, day 3.
    let shifted = number + 3
    return shifted - floorDivision(shifted, 7) * 7
  }

  /// The day `days` after this one, or before it if `days` is negative.
  package func plus(_ days: Int64) -> Day {
    Day(number + days)
  }

  /// Whether it's 29 February.
  var isLeapDay: Bool {
    let civil = civil
    return civil.month == 2 && civil.day == 29
  }

  /// As Java's `LocalDate` writes it (decision 117), `2001-01-01`: the year in at least four
  /// digits, after `-` when it's before year 0, `-0001`, and `+` when it's past 9999, `+10000`.
  package var description: String {
    let civil = civil
    let sign = civil.year < 0 ? "-" : civil.year > 9_999 ? "+" : ""
    return "\(sign)\(padded(civil.year.magnitude, 4))-\(padded(civil.month, 2))-"
      + padded(civil.day, 2)
  }

  package static func < (left: Day, right: Day) -> Bool {
    left.number < right.number
  }
}

/// A day's year, month and day of the month.
struct Civil: Equatable {
  let year: Int64
  let month: Int64
  let day: Int64
}

/// `number` in at least `width` digits, zeros before it.
func padded(_ number: some BinaryInteger, _ width: Int) -> String {
  let digits = String(number)
  return String(repeating: "0", count: max(0, width - digits.count)) + digits
}

/// `dividend` over `divisor`, toward negative infinity: so a day before 1970 is in the year,
/// era and week it's in.
func floorDivision<T: BinaryInteger>(_ dividend: T, _ divisor: T) -> T {
  let quotient = dividend / divisor
  return dividend % divisor < 0 ? quotient - 1 : quotient
}

/// Whether `year` has a 29 February: every fourth year, but not a century, unless it's every
/// fourth century.
func isLeapYear(_ year: Int64) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

/// How many days `month` of `year` has.
func monthLength(_ year: Int64, _ month: Int64) -> Int64 {
  switch month {
  case 2: isLeapYear(year) ? 29 : 28
  case 4, 6, 9, 11: 30
  default: 31
  }
}

/// Whether `year`'s ISO week-year has a week 53: its 28 December, always in its last week, is in
/// week 53, as it is when the year starts on a Thursday, or a leap year on a Wednesday.
func hasWeek53(_ year: Int64) -> Bool {
  let starts = Day(year: year, month: 1, day: 1).weekday
  return starts == 3 || (starts == 2 && isLeapYear(year))
}
