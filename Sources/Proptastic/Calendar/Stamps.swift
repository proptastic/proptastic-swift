import Foundation

/// A day and a time on it, with no zone: a `Date` read in UTC.
package struct DateTime: Comparable, CustomStringConvertible {
  package let day: Day
  let time: TimeOfDay

  /// The day `days` after 1970's first and `nanos` into it, which may be past its end or before
  /// its start.
  package init(day: Day, nanos: Int64) {
    let perDay = Int64(nanosPerDay)
    let days = floorDivision(nanos, perDay)
    self.day = day.plus(days)
    time = TimeOfDay(nanos: UInt64(nanos - days * perDay))
  }

  /// The date-time nearest `date`, to the nanosecond, read in UTC; nil past the days a date
  /// domain draws.
  init?(nearest date: Date) {
    guard let day = Day(date: date) else { return nil }
    // From 2001, as a `Date` holds it, so a time near then keeps its nanoseconds.
    let within = date.timeIntervalSinceReferenceDate - day.fromAnchor
    self.init(day: day, nanos: Int64((within * 1e9).rounded()))
  }

  /// The date-time a nanosecond later, or sooner where `nanos` is -1.
  func moved(_ nanos: Int64) -> DateTime {
    DateTime(day: day, nanos: Int64(time.nanos) + nanos)
  }

  /// Its instant, the `Date` nearest it: so a later date-time is never a sooner date, and one on a
  /// grid of milliseconds is the `Date` its millisecond reads as from 2001, `Double(k) / 1_000`.
  var date: Date {
    let days = Int128(day.number - anchorDay.number)
    let nanos = days * Int128(nanosPerDay) + Int128(time.nanos)
    return Date(timeIntervalSinceReferenceDate: seconds(nanos: nanos))
  }

  /// As ISO 8601 writes it, `2001-01-01T00:00`.
  package var description: String { "\(day)T\(time)" }

  /// Nanoseconds into its day.
  package var nanos: UInt64 { time.nanos }

  package static func < (left: DateTime, right: DateTime) -> Bool {
    (left.day, left.time) < (right.day, right.time)
  }
}

/// What `dateTimes()` and `instants()` draw by: a day as `Days` draws one, with its edges, then a
/// time on it as `Clock` draws one, so a counterexample shrinks toward `2001-01-01T00:00`
/// (decision 81). A bound holds the time only on the bound's own day.
struct Stamps {
  let days: Days
  /// The times on a day no bound is on.
  let anyDay: Clock
  /// The times on a bound's own day.
  let boundDays: [Day: Clock]

  /// Any time on any day of the window: what a refused domain keeps, as it never draws.
  static let window = Stamps(days: .window, anyDay: .wholeDay, boundDays: [:])

  private init(days: Days, anyDay: Clock, boundDays: [Day: Clock]) {
    self.days = days
    self.anyDay = anyDay
    self.boundDays = boundDays
  }

  /// The date-times from `low` to `high`, on `step`'s grid where there is one, a domain written
  /// as `said`; an unsaid bound as `Days` takes one. A low bound off the grid moves to its next
  /// point. Refused with none, or a step that doesn't divide a day.
  init(said: String, low: DateTime?, high: DateTime?, step: GridStep?) throws(Refused) {
    let grid = try step?.dividingADay(said)
    let low = grid.map { grid in onGrid(from: low, grid) } ?? low
    if let low, let high, low > high {
      throw Refused(
        reason: """
          proptastic: \(said) has no values, because \(low) is after \(high).
          Swap the bounds, or drop one.
          """)
    }
    days = try Days(said: said, low: low?.day, high: high?.day, leaving: [])
    // Each day with a bound on it has a point of the grid: the low bound is one, and a high
    // bound's day starts with one unless the low bound is on it too.
    let times = { (day: Day?) in
      let from = low.flatMap { low in low.day == day ? low.time : nil }
      let to = high.flatMap { high in high.day == day ? high.time : nil }
      return Clock(
        low: from ?? TimeOfDay(nanos: 0), high: to ?? TimeOfDay(nanos: nanosPerDay - 1),
        grid: grid)
    }
    anyDay = times(nil)
    var boundDays: [Day: Clock] = [:]
    for day in [low?.day, high?.day].compactMap({ $0 }) {
      boundDays[day] = times(day)
    }
    self.boundDays = boundDays
  }

  /// A day, then a time on it.
  func draw(_ source: Source) -> DateTime {
    let mark = source.mark
    let day = days.draw(source)
    // No edge and its place: an edge's class and member say nothing of the day before.
    if source.mark == mark + 2 { source.timeFollows() }
    let time = (boundDays[day] ?? anyDay).draw(source)
    return DateTime(day: day, nanos: Int64(time.nanos))
  }

  /// The choices that draw `at` with no edge: its day's, then its time's on that day.
  func plainChoices(of at: DateTime) -> [UInt64]? {
    guard let day = days.plainChoices(of: at.day),
      let time = (boundDays[at.day] ?? anyDay).plainChoices(of: at.time)
    else { return nil }
    return day + time
  }
}

/// The first point of the grid of `step` at or after `time`: on its day, or the next midnight.
private func onGrid(from time: DateTime?, _ step: UInt64) -> DateTime? {
  time.map { time in
    let first = (time.time.nanos + step - 1) / step * step
    return DateTime(day: time.day, nanos: Int64(first))
  }
}

extension Day {
  /// Seconds from Foundation's reference date, the anchor's midnight, to its midnight.
  var fromAnchor: Double {
    Double(number - anchorDay.number) * Day.seconds
  }
}

extension Clock {
  /// Any time of day.
  static let wholeDay = Clock.free(
    low: TimeOfDay(nanos: 0), high: TimeOfDay(nanos: nanosPerDay - 1),
    seconds: everyOf(0, 86_399))
}
