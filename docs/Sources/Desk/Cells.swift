// "Dates and times": a spreadsheet's cells, their dates as serials, read in and written out.
import Foundation

// snippet: import-export
let march1900 = day(1900, 3, 1)

/// The date of a 1900-system cell: Excel's serial 1 is 1 January 1900.
public func importDate(_ serial: Double) -> Date {
  let days = Int(serial.rounded(.down))
  let zero = days < 61 ? day(1899, 12, 31) : day(1899, 12, 30)
  return zero.plus(days, .day)
}

/// A date's 1900-system serial, a day lower before March 1900.
public func exportDate(_ date: Date) -> Double {
  let zero = date < march1900 ? day(1899, 12, 31) : day(1899, 12, 30)
  return Double(utc.dateComponents([.day], from: zero, to: date).day ?? 0)
}
// end snippet

/// The spreadsheet's two systems of serials: Excel's default, and the old Mac's.
public enum DateSystem: Sendable, CaseIterable {
  case excel1900
  case excel1904

  /// The moment serial 0 stands for; Excel 1900's from 1 March 1900 on.
  var zero: Date {
    switch self {
    case .excel1900: day(1899, 12, 30)
    case .excel1904: day(1904, 1, 1)
    }
  }
}

/// Seconds in a day.
let secondsPerDay = 86_400.0

/// A date and time from 1 March 1900 as a serial: days, and the time as a fraction of one.
public func toSerial(_ time: Date, _ system: DateSystem) -> Double {
  time.timeIntervalSince(system.zero) / secondsPerDay
}

/// The date and time of a serial from 1 March 1900, to the millisecond a cell keeps.
public func fromSerial(_ serial: Double, _ system: DateSystem) -> Date {
  let since = system.zero.timeIntervalSinceReferenceDate + serial * secondsPerDay
  let millis = (since * 1_000).rounded()
  return Date(timeIntervalSinceReferenceDate: millis / 1_000)
}
