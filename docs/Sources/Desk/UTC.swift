// "Dates and times": a day read in UTC, as proptastic's dates are.
import Foundation

// snippet: utc
/// The calendar proptastic's dates are read in: Gregorian, in UTC.
public let utc: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
  return calendar
}()

/// The day `year`-`month`-`day`, at midnight UTC.
public func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
  let parts = DateComponents(year: year, month: month, day: day)
  return utc.date(from: parts) ?? .distantPast
}

extension Date {
  /// This date `value` of `component` on: `day.plus(1, .month)`.
  public func plus(_ value: Int, _ component: Calendar.Component) -> Date {
    utc.date(byAdding: component, value: value, to: self) ?? self
  }
}
// end snippet

extension Date {
  /// Its day of the week, in UTC.
  public var weekday: Locale.Weekday {
    let days: [Locale.Weekday] = [
      .sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday,
    ]
    return days[utc.component(.weekday, from: self) - 1]
  }

  /// Its month, 1 to 12, in UTC.
  public var month: Int { utc.component(.month, from: self) }
}
