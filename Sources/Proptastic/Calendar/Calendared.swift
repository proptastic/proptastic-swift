/// A date or date-time domain as a module that draws on the calendar sees it: each value a day
/// and a time on it, with the choices that draw one plainly. What the serials module's
/// `.inSerials(…)` draws (decision 85). Drawn through a `Source`, it says its domain's refusal, or
/// the one a module gave it, so the property reports it in place of running.
package struct Calendared: Domain, Refusing {
  /// How its domain was written: `dates().atLeast(1950-06-01)`.
  package let said: String
  /// The first and last days of its domain's range.
  package let bounds: ClosedRange<Day>
  /// Whether its domain said a low bound.
  package let lowSaid: Bool
  /// Why it has no values; nil when it has some.
  let refusal: String?
  /// A value, with the calendar's edges.
  let drawing: (Source) -> DateTime
  /// The choices that draw a value with no edge.
  let plain: (DateTime) -> [UInt64]?
  /// Its domain from no sooner than a day's midnight.
  let raising: (Day) -> Calendared

  /// A value as its domain draws one, a day and a time on it.
  package func draw(_ source: Source) -> DateTime {
    drawing(source)
  }

  /// The choices that draw `at` with no edge; nil where its domain doesn't draw it so.
  package func plainChoices(of at: DateTime) -> [UInt64]? {
    plain(at)
  }

  /// Its domain from no sooner than `day`'s midnight: its low bound, said or not, where that's
  /// later, else `day`'s midnight, as though that were said.
  package func from(_ day: Day) -> Calendared {
    raising(day)
  }

  /// It refused for `reason`, unless its domain is refused already.
  package func refused(_ reason: String) -> Calendared {
    Calendared(
      said: said, bounds: bounds, lowSaid: lowSaid, refusal: refusal ?? reason, drawing: drawing,
      plain: plain, raising: raising)
  }
}

extension Dates {
  /// These dates, each at midnight, as a module sees them.
  package var calendared: Calendared {
    let raising = { (day: Day) in
      var kept = kept
      kept.low = max(days.bounds.lowerBound, day)
      return Dates(kept, written: written, refusal: refusal).calendared
    }
    return Calendared(
      said: written.said, bounds: days.bounds, lowSaid: kept.low != nil, refusal: refusal,
      drawing: { [days] source in DateTime(day: days.draw(source), nanos: 0) },
      plain: { [days] at in at.nanos == 0 ? days.plainChoices(of: at.day) : nil },
      raising: raising)
  }
}

extension DateTimes {
  /// These date-times as a module sees them.
  package var calendared: Calendared {
    let raising = { (day: Day) in
      var kept = kept
      let unsaid = DateTime(day: stamps.days.bounds.lowerBound, nanos: 0)
      kept.low = max(kept.low ?? unsaid, DateTime(day: day, nanos: 0))
      return DateTimes(kept, written: written, refusal: refusal).calendared
    }
    return Calendared(
      said: written.said, bounds: stamps.days.bounds, lowSaid: kept.low != nil,
      refusal: refusal, drawing: stamps.draw, plain: stamps.plainChoices(of:), raising: raising)
  }
}
