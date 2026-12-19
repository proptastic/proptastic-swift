import Foundation

/// Dates with times, each a `Date` read in UTC, from 1900 to 2100 unless bounded with
/// `.atLeast`, `.atMost`, `.greaterThan` and `.lessThan`: drawn as a date, as `dates()` draws one
/// with its edges, then a time on it, so a counterexample shrinks toward 2001-01-01T00:00, or the
/// bound nearest it (decision 81). A bound holds the time only on the bound's own day. Foundation
/// has no date-time without a zone, so one is the instant it is in UTC (S5).
///
/// ```swift
/// await forAll(dateTimes()).check { moment in
///   let read = try Date(moment.ISO8601Format(), strategy: .iso8601)
///   #expect(abs(read.timeIntervalSince(moment)) < 1)
/// }
/// ```
public func dateTimes() -> DateTimes {
  DateTimes(DateTimes.Kept(), written: Written(base: "dateTimes()"), refusal: nil)
}

/// Moments, each a `Date`, drawn as `dateTimes()` draws them in UTC: from 1900 to 2100 unless
/// bounded, a counterexample shrinking toward 2001-01-01T00:00:00Z, Foundation's reference date
/// (decision 81).
///
/// ```swift
/// await forAll(instants()).check { instant in
///   #expect(instant.addingTimeInterval(60) > instant)
/// }
/// ```
public func instants() -> DateTimes {
  DateTimes(DateTimes.Kept(), written: Written(base: "instants()"), refusal: nil)
}

/// Dates with times, each a `Date` read in UTC: made by `dateTimes()` and `instants()`.
public struct DateTimes: Domain, Refusing {
  let kept: Kept
  let written: Written
  let stamps: Stamps
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  /// What a domain keeps of what it was told: its ends, and its grid's step.
  struct Kept {
    var low: DateTime?
    var high: DateTime?
    var step: GridStep?
  }

  init(_ kept: Kept, written: Written, refusal: String?) {
    self.kept = kept
    self.written = written
    var stamps = Stamps.window
    var reason = refusal
    do throws(Refused) {
      stamps = try Stamps(said: written.said, low: kept.low, high: kept.high, step: kept.step)
    } catch {
      reason = reason ?? error.reason
    }
    self.stamps = stamps
    self.refusal = reason
  }

  /// A day, then a time on it, as near as a `Date` holds it.
  public func draw(_ source: Source) -> Date {
    stamps.draw(source).date
  }

  /// `date` or later.
  public func atLeast(_ date: Date) -> Self {
    bounded(.atLeast, date)
  }

  /// `date` or sooner.
  public func atMost(_ date: Date) -> Self {
    bounded(.atMost, date)
  }

  /// Later than `date`.
  public func greaterThan(_ date: Date) -> Self {
    bounded(.greaterThan, date)
  }

  /// Sooner than `date`.
  public func lessThan(_ date: Date) -> Self {
    bounded(.lessThan, date)
  }

  /// Only times a whole number of `step`s from midnight: `.every(.seconds(3_600))`. The step must
  /// divide a day; a low bound off the grid moves to its next point.
  ///
  /// ```swift
  /// await forAll(dateTimes().every(.seconds(3_600))).check { hour in
  ///   #expect(hour.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600) == 0)
  /// }
  /// ```
  public func every(_ step: Duration) -> Self {
    var kept = kept
    kept.step = GridStep(step)
    let written = written.then("every(\(sourceText(of: step)))")
    return DateTimes(kept, written: written, refusal: refusal)
  }

  /// These date-times bounded by `bound` at `date`: the date-time nearest `date`, moved a
  /// nanosecond at a time until its `Date` holds to the bound, as a `Date` far from 2001 holds
  /// less than a microsecond. Refused for a date past those drawn.
  private func bounded(_ bound: BoundWord, _ date: Date) -> Self {
    guard var at = DateTime(nearest: date) else {
      let written = written.then("\(bound)(\(date))")
      return DateTimes(kept, written: written, refusal: refusal ?? pastTheDays(written, date))
    }
    while !bound.holds(at.date, date) {
      at = at.moved(bound.direction)
    }
    var kept = kept
    if bound.raises {
      kept.low = at
    } else {
      kept.high = at
    }
    return DateTimes(kept, written: written.then("\(bound)(\(at))"), refusal: refusal)
  }
}

/// One of the four bounds, and how a `Date` holds to it.
enum BoundWord {
  case atLeast, atMost, greaterThan, lessThan

  /// Which way a bound moves, a nanosecond at a time, until a date holds to it: later for a low
  /// bound, sooner for a high one.
  var direction: Int64 {
    raises ? 1 : -1
  }

  /// Whether it's a low bound, raising the range's least.
  var raises: Bool {
    self == .atLeast || self == .greaterThan
  }

  /// Whether `at` is within this bound of `date`.
  func holds(_ at: Date, _ date: Date) -> Bool {
    switch self {
    case .atLeast: at >= date
    case .atMost: at <= date
    case .greaterThan: at > date
    case .lessThan: at < date
    }
  }
}
