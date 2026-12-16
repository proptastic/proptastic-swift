// "Dates and times": a desk's business calendar.
import Foundation

// snippet: business-calendar
/// The days a desk doesn't trade: its weekend, and its holidays.
public struct BusinessCalendar: Sendable {
  /// The days of the week it never trades.
  public let weekend: Set<Locale.Weekday>
  /// The dates it closes on.
  public let holidays: Set<Date>

  /// A calendar of `weekend` and `holidays`.
  public init(weekend: Set<Locale.Weekday>, holidays: Set<Date>) {
    self.weekend = weekend
    self.holidays = holidays
  }

  /// Whether the desk trades on `day`.
  public func isBusinessDay(_ day: Date) -> Bool {
    !weekend.contains(day.weekday) && !holidays.contains(day)
  }

  /// The day itself if it's a business day, else the next one.
  public func following(_ day: Date) -> Date {
    var next = day
    while !isBusinessDay(next) { next = next.plus(1, .day) }
    return next
  }

  /// Following, unless that leaves the month: then the business day before.
  public func modifiedFollowing(_ day: Date) -> Date {
    let next = following(day)
    if next.month == day.month { return next }
    var before = day.plus(-1, .day)
    while !isBusinessDay(before) { before = before.plus(-1, .day) }
    return before
  }

  /// `days` business days after `day`; before it when negative.
  public func plusBusinessDays(_ day: Date, _ days: Int) -> Date {
    let step = days.signum()
    var at = day
    var left = days.magnitude
    while left > 0 {
      at = at.plus(step, .day)
      if isBusinessDay(at) { left -= 1 }
    }
    return at
  }

  /// The business days in [from, to), negative when to is before from.
  public func businessDaysBetween(_ from: Date, _ to: Date) -> Int {
    if to < from { return -businessDaysBetween(to, from) }
    var count = 0
    var day = from
    while day < to {
      if isBusinessDay(day) { count += 1 }
      day = day.plus(1, .day)
    }
    return count
  }
}
// end snippet
