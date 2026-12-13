/// Nanoseconds in a second, as a length is counted.
private let second = Int128(nanosPerSecond)

/// The longest a length is unless bounded: the dates' window, 73,414 days, less a nanosecond, so
/// any two instants of the window are at most this far apart.
private let longest = 73_414 * Int128(nanosPerDay) - 1

/// The shortest and longest lengths a `Duration`'s whole seconds hold, in nanoseconds.
private let held = (
  least: Int128(Int64.min) * second, most: Int128(Int64.max) * second + second - 1
)

/// The edges, each either way, the shortest first: zero, a nanosecond, a second, 23 hours, a day
/// and 25 hours.
private let durationEdges = [
  0, 1, second, 23 * 3_600 * second, Int128(nanosPerDay), 25 * 3_600 * second,
]

/// Lengths of time, Swift's `Duration`, signed, within any two instants of the dates' window,
/// 73,414 days, unless bounded with `.atLeast`, `.atMost`, `.greaterThan` and `.lessThan`: whole
/// seconds most tries, a fraction of a second one try in 8, and about one try in five an edge,
/// zero, a nanosecond, a second, 23 hours, a day or 25 hours, each either way. A counterexample
/// shrinks toward zero, or the bound nearest it (decision 81).
public func durations() -> Durations {
  Durations(low: -longest, high: longest, written: Written(base: "durations()"), refusal: nil)
}

/// Lengths of time, Swift's `Duration`: made by `durations()`.
public struct Durations: Domain, Refusing {
  /// The shortest and longest lengths, in nanoseconds.
  let low: Int128
  let high: Int128
  let written: Written
  /// The whole seconds, each counted from the nearest second to zero.
  let seconds: Whole
  /// The edges within the bounds, the shortest first, in nanoseconds.
  let edges: [Int128]
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  init(low: Int128, high: Int128, written: Written, refusal: String?) {
    self.low = low
    self.high = high
    self.written = written
    let empty = low > high
    seconds = signedWhole(
      floorDivision(low, second), max(floorDivision(high, second), floorDivision(low, second)))
    let either = durationEdges.flatMap { edge in edge == 0 ? [0] : [edge, -edge] }
    edges = either.filter { edge in low <= edge && edge <= high }
    let swapped = """
      proptastic: \(written.said) has no values, because \(length(low)) is after \
      \(length(high)).
      Swap the bounds, or drop one.
      """
    self.refusal = refusal ?? (empty ? swapped : nil)
  }

  /// Whether it's an edge, where any is in range, then which; else whole seconds, then one try in
  /// 8 a fraction.
  public func draw(_ source: Source) -> Duration {
    if !edges.isEmpty && source.edge(calendarEdgeShare) {
      return length(edges[Int(source.even(UInt64(edges.count - 1)))])
    }
    let start = Int128(bitPattern: seconds.draw(source) ^ signBit) * second
    let least = max(low - start, 0)
    let most = min(high - start, second - 1)
    let fraction =
      least == most || !source.flag(fractionChance)
      ? 0 : Int128(source.choice(UInt64(most - least)))
    return length(start + least + fraction)
  }

  /// `length` or longer.
  public func atLeast(_ length: Duration) -> Self {
    bounded("atLeast", length, low: nanoseconds(length, up: true), high: high)
  }

  /// `length` or shorter.
  public func atMost(_ length: Duration) -> Self {
    bounded("atMost", length, low: low, high: nanoseconds(length, up: false))
  }

  /// Longer than `length`.
  public func greaterThan(_ length: Duration) -> Self {
    bounded("greaterThan", length, low: nanoseconds(length, up: false) + 1, high: high)
  }

  /// Shorter than `length`.
  public func lessThan(_ length: Duration) -> Self {
    bounded("lessThan", length, low: low, high: nanoseconds(length, up: true) - 1)
  }

  /// These lengths from `low` to `high`, said with `word(length)` after them, each held to what a
  /// `Duration` holds.
  private func bounded(_ word: String, _ length: Duration, low: Int128, high: Int128) -> Self {
    Durations(
      low: max(low, held.least), high: min(high, held.most),
      written: written.then("\(word)(\(sourceText(of: length)))"), refusal: refusal)
  }
}

/// The signed whole numbers from `least` to `most`, from 0 outwards.
private func signedWhole(_ least: Int128, _ most: Int128) -> Whole {
  Whole(
    min: UInt128(bitPattern: least) ^ signBit, max: UInt128(bitPattern: most) ^ signBit,
    zero: signBit)
}

/// The length of `nanos` nanoseconds.
private func length(_ nanos: Int128) -> Duration {
  let seconds = floorDivision(nanos, second)
  return .seconds(Int64(seconds)) + .nanoseconds(Int64(nanos - seconds * second))
}

/// `length` in nanoseconds, a part of one cut toward the shorter, or the longer where `up`.
func nanoseconds(_ length: Duration, up: Bool) -> Int128 {
  let (seconds, attos) = length.components
  let total = Int128(seconds) * 1_000_000_000_000_000_000 + Int128(attos)
  let perNano: Int128 = 1_000_000_000
  return up ? -floorDivision(-total, perNano) : floorDivision(total, perNano)
}

/// `length` as Swift writes it: `.seconds(5)` for whole seconds, `.nanoseconds(5)` for whole
/// nanoseconds, else as it describes itself.
func sourceText(of length: Duration) -> String {
  let nanos = nanoseconds(length, up: false)
  if nanoseconds(length, up: true) != nanos {
    return "\(length)"
  }
  return nanos % second == 0 ? ".seconds(\(nanos / second))" : ".nanoseconds(\(nanos))"
}

extension Step {
  /// `length` as a grid's step: 0, which no grid takes, where it isn't a whole number of
  /// nanoseconds from 1 to a day.
  init(_ length: Duration) {
    let nanos = nanoseconds(length, up: false)
    let whole = nanoseconds(length, up: true) == nanos
    let held = whole && nanos >= 1 && nanos <= Int128(nanosPerDay)
    self.init(nanos: held ? UInt64(nanos) : 0, said: sourceText(of: length))
  }
}
