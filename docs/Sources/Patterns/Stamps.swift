import Foundation

// snippet: stamps
/// Times and dates as text, in UTC.
public enum Stamps {
  static let utc = TimeZone(identifier: "UTC") ?? .gmt

  /// A time to the minute, written with the 12-hour clock's hour where
  /// the 24-hour clock's was meant.
  public static func time(_ time: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = utc
    let hour = calendar.component(.hour, from: time) % 12
    let minute = calendar.component(.minute, from: time)
    return String(format: "%02d:%02d", hour, minute)
  }

  /// The time `HH:mm` says, on the day `times()` draws on.
  public static func readTime(_ text: String) -> Date? {
    let parts = text.split(separator: ":").compactMap { Int($0) }
    guard parts.count == 2 else { return nil }
    let seconds = parts[0] * 3_600 + parts[1] * 60
    return Date(timeIntervalSinceReferenceDate: Double(seconds))
  }

  /// A date, written with the week's year where the calendar's was meant.
  public static func date(_ date: Date) -> String {
    formatter("YYYY-MM-dd").string(from: date)
  }

  /// The date `text` writes, `2026-12-15`, or nil.
  public static func readDate(_ text: String) -> Date? {
    formatter("yyyy-MM-dd").date(from: text)
  }

  static func formatter(_ format: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .iso8601)
    formatter.timeZone = utc
    formatter.dateFormat = format
    return formatter
  }
}
// end snippet
