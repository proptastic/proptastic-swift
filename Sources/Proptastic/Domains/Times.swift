import Foundation

/// The times of day where 12- and 24-hour clocks and rounding break, the earliest first, as
/// nanoseconds of the day (decision 146).
private let timeEdges: [UInt64] = [
  0, 500, 500_000, 3_599 * nanosPerSecond, 43_199 * nanosPerSecond, 43_200 * nanosPerSecond,
  46_799 * nanosPerSecond, 46_800 * nanosPerSecond, 86_399 * nanosPerSecond,
  nanosPerDay - 500_000, nanosPerDay - 500, nanosPerDay - 1,
]

/// Times of day, each a `Date` on Foundation's reference day, 1 January 2001 in UTC, so its
/// `timeIntervalSinceReferenceDate` is the seconds since midnight: from midnight to the last
/// nanosecond before the next unless bounded with `.atLeast`, `.atMost`, `.greaterThan` and
/// `.lessThan`, each bound read as its time of day in UTC. Foundation has no time of day, so a time
/// is the instant it falls on that day (S5).
///
/// Each is drawn as a second of the day, then one try in 8 a fraction of a second, or with
/// `.every(step)` on a grid of whole steps from midnight. A counterexample shrinks toward
/// midnight, the fraction first, or the bound nearest it. About one try in five it draws an edge:
/// midnight, half a microsecond and half a millisecond after it, 00:59:59, 11:59:59, noon,
/// 12:59:59, 13:00, 23:59:59, the half millisecond and half microsecond before midnight that round
/// up into the next day, and the day's last nanosecond (decisions 81 and 146).
///
/// ```swift
/// await forAll(times()).check { time in
///   #expect((0.0..<86_400).contains(time.timeIntervalSinceReferenceDate))
/// }
/// ```
public func times() -> Times {
  Times(Times.Kept(), written: Written(base: "times()"), refusal: nil)
}

/// Times of day, each a `Date` on 1 January 2001 in UTC: made by `times()`.
public struct Times: Domain, Refusing {
  let kept: Kept
  let written: Written
  let clock: Clock
  /// The edges in range and on the grid, the earliest first.
  let edges: [TimeOfDay]
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  /// What a domain keeps of what it was told: its ends, and its grid's step.
  struct Kept {
    var low = TimeOfDay(nanos: 0)
    var high = TimeOfDay(nanos: nanosPerDay - 1)
    var step: GridStep?
  }

  init(_ kept: Kept, written: Written, refusal: String?) {
    self.kept = kept
    self.written = written
    var clock = Clock.wholeDay
    var reason = refusal
    do throws(Refused) {
      clock = try Clock(said: written.said, low: kept.low, high: kept.high, step: kept.step)
    } catch {
      reason = reason ?? error.reason
    }
    self.clock = clock
    self.refusal = reason
    edges = timeEdges.filter { nanos in
      kept.low.nanos <= nanos && nanos <= kept.high.nanos && nanos % (kept.step?.nanos ?? 1) == 0
    }
    .map(TimeOfDay.init)
  }

  /// Whether it's an edge, where any is in range, then which; or the time as the clock draws it.
  public func draw(_ source: Source) -> Date {
    if !edges.isEmpty && source.edge(calendarEdgeShare) {
      return edges[Int(source.even(UInt64(edges.count - 1)))].date
    }
    return clock.draw(source).date
  }

  /// `time`'s time of day or later.
  public func atLeast(_ time: Date) -> Self {
    bounded("atLeast", time) { kept, at in kept.low = at }
  }

  /// `time`'s time of day or sooner.
  public func atMost(_ time: Date) -> Self {
    bounded("atMost", time) { kept, at in kept.high = at }
  }

  /// Times of day later than `time`'s.
  public func greaterThan(_ time: Date) -> Self {
    bounded("greaterThan", time) { kept, at in kept.low = TimeOfDay(nanos: at.nanos + 1) }
  }

  /// Times of day sooner than `time`'s.
  public func lessThan(_ time: Date) -> Self {
    bounded("lessThan", time) { kept, at in kept.high = TimeOfDay(nanos: at.nanos &- 1) }
  }

  /// Only times a whole number of `step`s from midnight: `.every(.seconds(900))`. The step must
  /// divide a day.
  public func every(_ step: Duration) -> Self {
    var kept = kept
    kept.step = GridStep(step)
    return Times(kept, written: written.then("every(\(sourceText(of: step)))"), refusal: refusal)
  }

  /// These times with the bound `word(time)` set by `set`, refused where it leaves none.
  private func bounded(_ word: String, _ time: Date, _ set: (inout Kept, TimeOfDay) -> Void)
    -> Self
  {
    guard let at = DateTime(nearest: time)?.time else {
      let written = written.then("\(word)(\(time))")
      return Times(kept, written: written, refusal: refusal ?? pastTheDays(written, time))
    }
    var kept = kept
    set(&kept, at)
    let written = written.then("\(word)(\(at))")
    return Times(kept, written: written, refusal: refusal ?? past(written, kept))
  }
}

/// Why `kept` has no time of day, where a bound moved it past the day's ends; nil when it hasn't.
private func past(_ written: Written, _ kept: Times.Kept) -> String? {
  // Past the last nanosecond by one, or before midnight, wrapped to the largest.
  guard kept.low.nanos == nanosPerDay || kept.high.nanos == .max else { return nil }
  let relation =
    kept.low.nanos == nanosPerDay ? "later than 23:59:59.999999999" : "sooner than 00:00"
  return "proptastic: \(written.said) has no values, because no time of day is \(relation)."
}

extension TimeOfDay {
  /// The instant it falls on Foundation's reference day, 1 January 2001 in UTC: the `Date`
  /// nearest it, so one on a grid of milliseconds is `Double(k) / 1_000` from midnight.
  var date: Date {
    Date(timeIntervalSinceReferenceDate: seconds(nanos: Int128(nanos)))
  }
}
