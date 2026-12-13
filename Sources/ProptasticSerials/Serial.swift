import Proptastic

/// A system of spreadsheet serial dates, a date and time as a number of days (decision 85).
public enum Serial: Sendable, CaseIterable {
  /// Excel's default: serial 1 is 1 January 1900, and serial 60 is 29 February 1900, a day that
  /// never was, kept from Lotus 1-2-3; from 1 March 1900, serial 61, a serial is the days since
  /// 30 December 1899. Nothing before 1900.
  case excel1900
  /// Excel's other system, once the Mac's default: serial 0 is 1 January 1904, 1,462 below
  /// 1900's.
  case excel1904
  /// OLE Automation's, as .NET's `DateTime.ToOADate` writes it: the days since midnight, 30
  /// December 1899, from 1 January 100; a negative value's fraction counts forward from its day,
  /// so -1.25 is 06:00 on 29 December 1899.
  case oleAutomation

  /// Its name, as a refusal says it.
  var name: String {
    switch self {
    case .excel1900: "Excel 1900"
    case .excel1904: "Excel 1904"
    case .oleAutomation: "OLE Automation"
    }
  }

  /// The first date it holds.
  var first: Day {
    switch self {
    case .excel1900: Day(year: 1_900, month: 1, day: 1)
    case .excel1904: excel1904Zero
    case .oleAutomation: Day(year: 100, month: 1, day: 1)
    }
  }

  /// `date`'s whole serial.
  func serial(of date: Day) -> Int64 {
    switch self {
    case .excel1900: date.number - oleZero.number - (date < march1900 ? 1 : 0)
    case .excel1904: date.number - excel1904Zero.number
    case .oleAutomation: date.number - oleZero.number
    }
  }

  /// `at`'s serial: its date's, and its time of day as a fraction of a day, after the day, so a
  /// negative OLE Automation value's fraction counts forward: 06:00 on 29 December 1899 is -1.25.
  func serial(of at: DateTime) -> Double {
    let day = Double(serial(of: at.day))
    let fraction = Double(at.nanos) / Double(nanosPerDay)
    return day < 0 ? day - fraction : day + fraction
  }

  /// The date and time whose serial is `serial`: none where none is, as for Excel 1900's 0 and
  /// 60, and none before its first day, which it doesn't hold: Excel 1900's 0 would be 31
  /// December 1899, a day before its serial 1 (decision 85).
  func dateTime(at serial: Double) -> DateTime? {
    // Not a number is none too: it's no nearer than any bound.
    guard serial.magnitude <= 1e7 else { return nil }
    let whole = serial.rounded(.towardZero)
    var date = (self == .excel1904 ? excel1904Zero : oleZero).plus(Int64(whole))
    if self == .excel1900 && date < march1900 {
      date = date.plus(1)
    }
    guard date >= first else { return nil }
    let nanos = ((serial - whole).magnitude * Double(nanosPerDay)).rounded()
    // A fraction that rounds to a whole day reads as the next day's midnight, which isn't it.
    let at = DateTime(day: date, nanos: Int64(nanos))
    return self.serial(of: at) == serial ? at : nil
  }
}

/// Day 0 of OLE Automation, and of Excel 1900 from 1 March 1900 on.
let oleZero = Day(year: 1_899, month: 12, day: 30)

/// Day 0 of Excel 1904.
let excel1904Zero = Day(year: 1_904, month: 1, day: 1)

/// 1 March 1900, serial 61 in Excel 1900: the day after the 29 February that never was.
let march1900 = Day(year: 1_900, month: 3, day: 1)

/// The last date every system holds: 31 December 9999, serial 2,958,465 in Excel 1900.
let lastDay = Day(year: 9_999, month: 12, day: 31)
