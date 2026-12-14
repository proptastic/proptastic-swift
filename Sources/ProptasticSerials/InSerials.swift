import Proptastic

extension Dates {
  /// These dates as serial numbers in `system`, a `Double` each: `.inSerials(.excel1900)`. Each
  /// drawn date, edges and all, is converted, so `.excluding`, the calendar's edges and the anchor
  /// carry over, and a counterexample shrinks with its date, to 36,892.0 in Excel 1900 and OLE
  /// Automation, 35,430.0 in Excel 1904. The serials no real date gives, Excel 1900's fictitious
  /// 60 among them, are edges where the range reaches them (decision 85). An unsaid low end
  /// starts at the system's first day; a range past what the system holds is refused.
  ///
  /// ```swift
  /// await forAll(dates().inSerials(.excel1900)).check { serial in
  ///   #expect(serial.rounded() == serial)
  /// }
  /// ```
  public func inSerials(_ system: Serial) -> InSerials {
    InSerials(calendared, system: system, times: false)
  }
}

extension DateTimes {
  /// These date-times as serial numbers in `system`, as `dates().inSerials(…)` draws them, with
  /// the times whose fraction of a day is 0, 0.5, a millisecond, or under half a millisecond
  /// before 1 as edges too.
  public func inSerials(_ system: Serial) -> InSerials {
    InSerials(calendared, system: system, times: true)
  }
}

/// How often a serial edge is drawn: about as often as one calendar class is.
let share = calendarEdgeShare / 8

/// Times of day whose fractions are edges, in nanoseconds: 0, 0.5, a millisecond, and under half
/// a millisecond before 1, which rounding to milliseconds carries into the next day.
let edgeTimes: [UInt64] = [0, nanosPerDay / 2, 1_000_000, nanosPerDay - 400_000]

/// Dates or dates and times as serial numbers in one `Serial` system: made by `.inSerials(…)` on
/// `dates()` or `dateTimes()`. Each drawn value, edges and all, converted, so a counterexample
/// shrinks with the date. One more class of edges joins the calendar's, drawn about as often as
/// one of them: the serials no real date gives, and, for date-times, the times whose fraction of a
/// day is 0, 0.5, a millisecond, or under half a millisecond before 1.
public struct InSerials: Domain {
  /// The dates or date-times drawn, within what the system holds.
  let values: Calendared
  /// The system each is a serial in.
  let system: Serial
  /// The serials the range reaches that no real date in it gives, or where systems meet.
  let serials: [Double]
  /// Whether the times' edges are drawn too.
  let times: Bool

  /// The serials of `values` in `system`, with the times' edges if `times`, refused where a bound
  /// said is outside what the system holds; a lower end left unsaid moves up to its first.
  init(_ values: Calendared, system: Serial, times: Bool) {
    let bounds = values.bounds
    if bounds.upperBound > lastDay || (values.lowSaid && bounds.lowerBound < system.first) {
      self.values = values.refused(
        "proptastic: \(values.said).inSerials(.\(system)) draws dates from \(system.first) to "
          + "\(lastDay), which \(system.name) holds; bound them within it")
    } else {
      self.values = values.from(system.first)
    }
    self.system = system
    serials = system.edges(within: self.values.bounds, times: times)
    self.times = times
  }

  /// How many edges it has: its serials', and the times'.
  var edgeCount: Int {
    serials.count + (times ? edgeTimes.count : 0)
  }

  /// The value first, then whether to put an edge in its place: so an edge's choices are the
  /// value's and more, never fewer, and a counterexample shrinks to the anchor's serial, not to
  /// the edge a shorter path reached first.
  public func draw(_ source: Source) -> Double {
    let mark = source.mark
    let value = source.draw(values)
    guard edgeCount > 0, source.edge(share) else { return system.serial(of: value) }
    let pick = Int(source.even(UInt64(edgeCount - 1)))
    let edge =
      pick < serials.count
      ? serials[pick]
      : system.serial(of: DateTime(day: value.day, nanos: Int64(edgeTimes[pick - serials.count])))
    source.plainly(
      from: mark, source.checked(self, draws: edge, from: plainChoices(of: edge), same: ==))
    return edge
  }

  /// The date and time's choices, where a real one has the serial, then no edge.
  func plainChoices(of serial: Double) -> [UInt64]? {
    guard let at = system.dateTime(at: serial), let plain = values.plainChoices(of: at) else {
      return nil
    }
    return plain + (edgeCount > 0 ? [0] : [])
  }
}

extension Serial {
  /// The serials it has that a range of dates, `bounds`, reaches but that no real date in it
  /// gives, or that sit where systems meet, the first the one a failure shrinks to: in Excel 1900
  /// the fictitious 60, 0, then 59 and 61 either side, and 1,462, where 1904's 0 falls; in OLE
  /// Automation, -1.25 for date-times, -1, and 0.
  func edges(within bounds: ClosedRange<Day>, times: Bool) -> [Double] {
    switch self {
    case .excel1900:
      let february28 = Day(year: 1_900, month: 2, day: 28)
      let fictitious: [Double] =
        bounds.contains(february28) && bounds.contains(march1900) ? [60] : []
      let others: [(serial: Double, day: Day)] = [
        (0, first), (59, february28), (61, march1900), (1_462, excel1904Zero),
      ]
      return fictitious + others.filter { other in bounds.contains(other.day) }.map(\.serial)
    case .excel1904:
      return bounds.contains(excel1904Zero) ? [0] : []
    case .oleAutomation:
      let before = oleZero.plus(-1)
      let beforeZero: [Double] = bounds.contains(before) ? (times ? [-1.25, -1] : [-1]) : []
      return beforeZero + (bounds.contains(oleZero) ? [0] : [])
    }
  }
}
