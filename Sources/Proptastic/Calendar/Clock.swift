/// Nanoseconds in a second.
let nanosPerSecond: UInt64 = 1_000_000_000

/// Nanoseconds in a day: a step must divide it.
package let nanosPerDay: UInt64 = 86_400 * nanosPerSecond

/// How often a time has a fraction of a second: one try in 8.
let fractionChance = 1.0 / 8

/// A time of day as its nanosecond, from midnight, 0, to `nanosPerDay` less 1.
struct TimeOfDay: Hashable, Comparable, CustomStringConvertible {
  let nanos: UInt64

  /// As ISO 8601 writes it, the way `java.time` does: `09:30`, `09:30:15`, `09:30:15.250`, with a
  /// fraction's digits in threes, as few as it needs.
  var description: String {
    let seconds = nanos / nanosPerSecond
    let fraction = nanos % nanosPerSecond
    let hours = "\(padded(seconds / 3_600, 2)):\(padded(seconds / 60 % 60, 2))"
    if seconds % 60 == 0 && fraction == 0 {
      return hours
    }
    return "\(hours):\(padded(seconds % 60, 2))\(fractionText(fraction))"
  }

  static func < (left: TimeOfDay, right: TimeOfDay) -> Bool {
    left.nanos < right.nanos
  }
}

/// A second's `fraction` in nanoseconds as ISO 8601 writes it after the second: none for 0, else
/// its digits in threes, as few as it needs.
func fractionText(_ fraction: UInt64) -> String {
  switch fraction {
  case 0: ""
  case _ where fraction % 1_000_000 == 0: ".\(padded(fraction / 1_000_000, 3))"
  case _ where fraction % 1_000 == 0: ".\(padded(fraction / 1_000, 6))"
  default: ".\(padded(fraction, 9))"
  }
}

/// A grid's step in nanoseconds, and how it was written.
struct GridStep {
  let nanos: UInt64
  let said: String

  /// `step`, refused unless it's a whole number of nanoseconds that divides a day, so its grid
  /// is the same every day, for a domain written as `said`.
  func dividingADay(_ said: String) throws(Refused) -> UInt64 {
    guard nanos > 0 && nanosPerDay % nanos == 0 else {
      throw Refused(
        reason: "proptastic: \(said) takes a step that divides a day, so its grid is the same "
          + "every day: \(self.said) doesn't")
    }
    return nanos
  }
}

/// What every time-of-day domain draws by: a time as its nanosecond of the day, drawn as its
/// second, then one try in 8 a fraction, or on a grid of whole steps from midnight (decision 81).
enum Clock {
  /// Each a whole number of steps from midnight: the grid's points, by their place from the
  /// first.
  case onGrid(step: UInt64, first: UInt64, points: Whole)
  /// Any time from `low` to `high`: a second, each as likely as another, then its fraction.
  case free(low: TimeOfDay, high: TimeOfDay, seconds: Whole)

  /// The times from `low` to `high`, on `step`'s grid where there is one, a domain written as
  /// `said`. Refused with none, or a step that doesn't divide a day.
  init(said: String, low: TimeOfDay, high: TimeOfDay, step: GridStep?) throws(Refused) {
    guard low <= high else {
      throw Refused(
        reason: """
          proptastic: \(said) has no values, because \(low) is after \(high).
          Swap the bounds, or drop one.
          """)
    }
    let grid = try step?.dividingADay(said)
    if let step, let grid, (low.nanos + grid - 1) / grid > high.nanos / grid {
      throw Refused(
        reason: "proptastic: \(said) has no values: no time between its bounds is a whole "
          + "\(step.said) from midnight")
    }
    self.init(low: low, high: high, grid: grid)
  }

  /// The times from `low` to `high`, on a grid of `grid` nanoseconds where there is one: a grid
  /// that divides a day, with a point between them.
  init(low: TimeOfDay, high: TimeOfDay, grid: UInt64?) {
    guard let grid else {
      let seconds = (low.nanos / nanosPerSecond, high.nanos / nanosPerSecond)
      self = .free(low: low, high: high, seconds: everyOf(seconds.0, seconds.1))
      return
    }
    let first = (low.nanos + grid - 1) / grid
    self = .onGrid(step: grid, first: first, points: everyOf(0, high.nanos / grid - first))
  }

  /// A time: a grid's point, or a second and, one try in 8, its fraction.
  func draw(_ source: Source) -> TimeOfDay {
    switch self {
    case .onGrid(let step, let first, let points):
      return TimeOfDay(nanos: (first + UInt64(points.evenly(source))) * step)
    case .free(let low, let high, let seconds):
      let second = UInt64(seconds.evenly(source))
      let (least, most) = fractions(second, low, high)
      let fraction = least == most || !source.flag(fractionChance) ? 0 : source.choice(most - least)
      return TimeOfDay(nanos: second * nanosPerSecond + least + fraction)
    }
  }

  /// The choices that draw `time`: the grid point's place, or the second, then whether it has a
  /// fraction where it can, and the fraction; nil for a time it doesn't draw.
  func plainChoices(of time: TimeOfDay) -> [UInt64]? {
    switch self {
    case .onGrid(let step, let first, let points):
      let point = time.nanos / step
      guard time.nanos % step == 0, point >= first else { return nil }
      return points.choices(of: UInt128(point - first))
    case .free(let low, let high, let seconds):
      let second = time.nanos / nanosPerSecond
      let fraction = time.nanos % nanosPerSecond
      let (least, most) = fractions(second, low, high)
      guard least <= fraction, fraction <= most, let index = seconds.choices(of: UInt128(second))
      else { return nil }
      if least == most { return index }
      return index + (fraction == least ? [0] : [1, fraction - least])
    }
  }
}

/// The least and most nanoseconds into `second` a time from `low` to `high` has: all of them,
/// but on a bound's own second.
private func fractions(_ second: UInt64, _ low: TimeOfDay, _ high: TimeOfDay) -> (UInt64, UInt64) {
  let least = second == low.nanos / nanosPerSecond ? low.nanos % nanosPerSecond : 0
  let most =
    second == high.nanos / nanosPerSecond ? high.nanos % nanosPerSecond : nanosPerSecond - 1
  return (least, most)
}

/// The whole numbers from `least` to `most`, the least first.
func everyOf(_ least: UInt64, _ most: UInt64) -> Whole {
  Whole(min: UInt128(least), max: UInt128(most), zero: 0)
}

extension Whole {
  /// One number's key, each as likely as another at random: for picking among equals, as a
  /// calendar's days are.
  func evenly(_ source: Source) -> UInt128 {
    at(UInt128(source.even(UInt64(bound))))
  }
}
