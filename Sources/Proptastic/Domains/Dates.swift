import Foundation

/// Calendar dates, each a `Date` at midnight UTC, from 1 January 1900 to 31 December 2100 unless
/// bounded with `.atLeast`, `.atMost`, `.greaterThan` and `.lessThan`, each bound read as its day
/// in UTC. Foundation has no civil date, so a date is the instant its day starts, read through a
/// `Calendar` in UTC (S5).
///
/// About one try in five is a calendar edge (decision 80): a leap day, a month end, the ISO
/// week-year's seam, a quarter end, and after `.excluding` or `.on` the days a business calendar
/// turns on. A counterexample shrinks toward Monday 1 January 2001, Foundation's reference date,
/// or the allowed day nearest it. `.excluding(…)` and `.on(…)` are drawn by construction, never by
/// filter (decision 79): the days they allow are listed once, when the domain is made, and each
/// draw picks one by its index, so no try is discarded and no shrink lands on a day left out.
///
/// ```swift
/// var gregorian = Calendar(identifier: .gregorian)
/// gregorian.timeZone = .gmt
/// let utc = gregorian
/// await forAll(dates().excluding(.saturday, .sunday)).check { day in
///   #expect(!utc.isDateInWeekend(day))
/// }
/// ```
public func dates() -> Dates {
  Dates(Dates.Kept(), written: Written(base: "dates()"), refusal: nil)
}

/// Calendar dates, each a `Date` at midnight UTC: made by `dates()`.
public struct Dates: Domain, Refusing {
  let kept: Kept
  let written: Written
  let days: Days
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  /// What a domain keeps of what it was told: its ends, and what leaves days out.
  struct Kept {
    var low: Day?
    var high: Day?
    var leaving: [Leave] = []
  }

  init(_ kept: Kept, written: Written, refusal: String?) {
    self.kept = kept
    self.written = written
    var days = Days.window
    var reason = refusal
    if refusal == nil {
      do {
        days = try Days(said: written.said, low: kept.low, high: kept.high, leaving: kept.leaving)
      } catch {
        reason = error.reason
      }
    }
    self.days = days
    self.refusal = reason
  }

  /// The day the choices give, at its midnight in UTC.
  public func draw(_ source: Source) -> Date {
    days.draw(source).date
  }

  /// `date`'s day or later.
  public func atLeast(_ date: Date) -> Self {
    bounded("atLeast", date) { kept, day in kept.low = day }
  }

  /// `date`'s day or sooner.
  public func atMost(_ date: Date) -> Self {
    bounded("atMost", date) { kept, day in kept.high = day }
  }

  /// Days after `date`'s.
  public func greaterThan(_ date: Date) -> Self {
    bounded("greaterThan", date) { kept, day in kept.low = day.plus(1) }
  }

  /// Days before `date`'s.
  public func lessThan(_ date: Date) -> Self {
    bounded("lessThan", date) { kept, day in kept.high = day.plus(-1) }
  }

  /// These dates but those on `weekdays`: `.excluding(.saturday, .sunday)`. Drawn by
  /// construction, so within 100,000 days; refused if no day is left.
  public func excluding(_ weekdays: Locale.Weekday...) -> Self {
    let out = Set(weekdays.compactMap(mondayZero))
    return leaving("excluding(\(listed(weekdays)))") { day in out.contains(day.weekday) }
  }

  /// These dates but `dates`, each read as its day in UTC: a test's own holidays. Drawn by
  /// construction, so within 100,000 days; refused if no day is left.
  public func excluding(_ dates: Date...) -> Self {
    excluding(dates)
  }

  /// These dates but `dates`, each read as its day in UTC: `.excluding(holidays)`, a test's own
  /// set. Drawn by construction, so within 100,000 days; refused if no day is left.
  public func excluding(_ dates: some Sequence<Date>) -> Self {
    let out = Set(dates.compactMap(Day.init(date:)))
    return leaving("excluding(…)") { day in out.contains(day) }
  }

  /// These dates but those `leaves` is true for: `.excluding { date in isHoliday(date) }`. Drawn
  /// by construction, so within 100,000 days; refused if no day is left.
  public func excluding(_ leaves: @escaping (Date) -> Bool) -> Self {
    leaving("excluding(…)") { day in leaves(day.date) }
  }

  /// Only dates on `weekdays`: `.on(.saturday, .sunday)`. Drawn by construction, as `excluding`
  /// is.
  ///
  /// ```swift
  /// var gregorian = Calendar(identifier: .gregorian)
  /// gregorian.timeZone = .gmt
  /// let utc = gregorian
  /// await forAll(dates().on(.saturday, .sunday)).check { day in
  ///   #expect(utc.isDateInWeekend(day))
  /// }
  /// ```
  public func on(_ weekdays: Locale.Weekday...) -> Self {
    let kept = Set(weekdays.compactMap(mondayZero))
    return leaving("on(\(listed(weekdays)))") { day in !kept.contains(day.weekday) }
  }

  /// These dates with `leave` leaving more out, said with `word` after them.
  private func leaving(_ word: String, _ leave: @escaping Leave) -> Self {
    var kept = kept
    kept.leaving.append(leave)
    return Dates(kept, written: written.then(word), refusal: refusal)
  }

  /// These dates with the bound `word(date)` set by `set`, refused for a date past those
  /// proptastic draws.
  private func bounded(_ word: String, _ date: Date, _ set: (inout Kept, Day) -> Void) -> Self {
    let day = Day(date: date)
    let written = written.then("\(word)(\(day.map(String.init(describing:)) ?? "\(date)"))")
    guard let day else {
      return Dates(kept, written: written, refusal: refusal ?? pastTheDays(written, date))
    }
    var kept = kept
    set(&kept, day)
    return Dates(kept, written: written, refusal: refusal)
  }
}

/// Why a domain written as `written` has no values, as `date` is past the days a date domain
/// draws.
func pastTheDays(_ written: Written, _ date: Date) -> String {
  "proptastic: \(written.said) has no values, because \(date) is past the dates it draws, "
    + "\(dayLimits.first) to \(dayLimits.last)."
}

/// The weekdays as Swift writes them: `.saturday, .sunday`.
private func listed(_ weekdays: [Locale.Weekday]) -> String {
  weekdays.map { weekday in ".\(weekday)" }.joined(separator: ", ")
}

/// The days of the week from Monday, as ISO 8601 counts them.
private let fromMonday: [Locale.Weekday] = [
  .monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday,
]

/// `weekday`'s number, Monday 0 to Sunday 6, as `Day.weekday` counts.
private func mondayZero(_ weekday: Locale.Weekday) -> Int64? {
  fromMonday.firstIndex(of: weekday).map(Int64.init)
}

extension Day {
  /// Seconds in a day.
  static let seconds = 86_400.0

  /// The day `date` is in, read in UTC; nil past the days a date domain draws, or for a date
  /// that isn't a number of seconds.
  init?(date: Date) {
    let days = (date.timeIntervalSince1970 / Day.seconds).rounded(.down)
    guard
      Double(dayLimits.first.number) <= days && days <= Double(dayLimits.last.number)
    else { return nil }
    self.init(Int64(days))
  }

  /// Its midnight in UTC.
  var date: Date {
    Date(timeIntervalSince1970: Double(number) * Day.seconds)
  }
}
