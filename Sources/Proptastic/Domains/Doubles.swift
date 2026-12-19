/// Every `Double`, NaN and the infinities among them; `.finite()` leaves those out, and so does
/// any bound: `.atLeast(0)`, `.lessThan(1)`.
///
/// A try draws a whole number first, then one with sixteenths, then anything in range, so a
/// counterexample shrinks to the plainest number that still fails, `0.0` if it can. Unbounded, it
/// also draws NaN, the infinities, -0.0 and the smallest subnormal, one try in 16 among them, in
/// place of a number drawn first: so a special is always more choices than the number beside it.
/// And one try in 16 it draws one of the finite edges in range: the amounts of money binary can't
/// hold, rounding ties and the values printing turns on (decisions 145 and 157).
///
/// ```swift
/// await forAll(doubles()).check { number in
///   #expect(number.isNaN || Double(String(number)) == number)
/// }
/// ```
public func doubles() -> Doubles<Double> {
  Doubles(written: Written(base: "doubles()"))
}

/// Every `Float`, drawn by the laws `doubles()` follows, in its own range.
///
/// ```swift
/// await forAll(floats().finite()).check { number in
///   #expect(Float(Double(number)) == number)
/// }
/// ```
public func floats() -> Doubles<Float> {
  Doubles(written: Written(base: "floats()"))
}

/// Floating-point numbers of type `T` in a range: made by `doubles()` or `floats()`.
public struct Doubles<T: BinaryFloatingPoint>: Domain, Refusing {
  let range: ClosedRange<T>
  /// Whether NaN, the infinities, -0.0 and the smallest subnormal are drawn too.
  let specials: Bool
  /// The finite edges in range, in the contract's order.
  let edges: [T]
  let written: Written
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  init(written: Written) {
    let most = T.greatestFiniteMagnitude
    self.init(-most...most, specials: true, written: written, refusal: nil)
  }

  private init(_ range: ClosedRange<T>, specials: Bool, written: Written, refusal: String?) {
    self.range = range
    self.specials = specials
    edges = finiteEdges().filter { edge in range.contains(edge) }
    self.written = written
    self.refusal = refusal
  }

  /// The number drawn, or, where a law's near draw hints, a neighbour of it (decision 171): none
  /// for NaN or the infinities.
  public func draw(_ source: Source) -> T {
    let drawn = plainly(source)
    guard drawn.isFinite, let hint = source.hint else { return drawn }
    source.tookHint()
    return near(drawn, hint)
  }

  /// The neighbour of `drawn` that `hint` says, in `T`'s own arithmetic: up where its bit 0 is
  /// clear, else down; the next number that way where `(hint >> 1) % 3` is 0, else 2^k added that
  /// way, k from -60 to 60; held within the bounds by the total order, so -0.0 is below a bound of
  /// 0.0 and held to it.
  func near(_ drawn: T, _ hint: UInt64) -> T {
    let up = hint & 1 == 0
    let moved: T
    if (hint >> 1) % 3 == 0 {
      moved = up ? drawn.nextUp : drawn.nextDown
    } else {
      let step = T(sign: .plus, exponent: T.Exponent(Int((hint >> 3) % 121) - 60), significand: 1)
      moved = up ? drawn + step : drawn - step
    }
    let least = range.lowerBound.isTotallyOrdered(belowOrEqualTo: moved) ? moved : range.lowerBound
    return least.isTotallyOrdered(belowOrEqualTo: range.upperBound) ? least : range.upperBound
  }

  /// A whole number, sixteenths or any in range; then, where unbounded, a special one try in 16;
  /// then, where any is in range, one of the finite edges one try in 16.
  private func plainly(_ source: Source) -> T {
    let value = T(number(source, Double(range.lowerBound), Double(range.upperBound)))
    // After the number, so a special is always more choices than the number beside it: shrinking
    // prefers fewer, and lowering the flag leaves that number.
    if specials && source.flag(specialChance) {
      return specialNumbers()[Int(source.even(4))]
    }
    if !edges.isEmpty && source.flag(edgeChance) {
      return edges[Int(source.even(UInt64(edges.count - 1)))]
    }
    return value
  }

  /// Finite numbers only: no NaN, no infinities, no -0.0 and no subnormal special. A bounded
  /// range is always finite.
  ///
  /// ```swift
  /// await forAll(doubles().finite()).check { number in
  ///   #expect(!(number * 0).isNaN)
  /// }
  /// ```
  public func finite() -> Self {
    Doubles(range, specials: false, written: written.then("finite()"), refusal: refusal)
  }

  /// `bound` or more.
  public func atLeast(_ bound: T) -> Self {
    bounded("atLeast(\(bound))", bound, range.upperBound)
  }

  /// `bound` or less.
  public func atMost(_ bound: T) -> Self {
    bounded("atMost(\(bound))", range.lowerBound, bound)
  }

  /// More than `bound`.
  public func greaterThan(_ bound: T) -> Self {
    bounded("greaterThan(\(bound))", bound.nextUp, range.upperBound)
  }

  /// Less than `bound`.
  public func lessThan(_ bound: T) -> Self {
    bounded("lessThan(\(bound))", range.lowerBound, bound.nextDown)
  }

  /// This domain, refused for `refusal`: a range written with no values in it, `1.5..<1.5`.
  func refusing(_ refusal: String) -> Self {
    Doubles(range, specials: specials, written: written, refusal: refusal)
  }

  /// This domain from `min` to `max`, finite, said with `word` after it: an empty range refused.
  private func bounded(_ word: String, _ min: T, _ max: T) -> Self {
    let written = written.then(word)
    guard refusal == nil, min <= max else {
      let refusal =
        refusal ?? """
          proptastic: \(written.said) has no values, because \(min) is above \(max).
          Swap the bounds, or drop one:
            \(written.base).atLeast(\(max)).atMost(\(min))
          """
      return Doubles(range, specials: specials, written: written, refusal: refusal)
    }
    return Doubles(min...max, specials: false, written: written, refusal: nil)
  }
}

/// How often an unbounded number is one of the specials at random.
let specialChance = 1.0 / 16

/// How often a number is one of the finite edges in its range at random.
let edgeChance = 1.0 / 16

/// Fractions in sixteenths: short to print, exact in binary.
let sixteenths: UInt64 = 16

/// The fraction's choices: its bound, the whole unit, and its ends, 0 and the unit.
let fractionUnit: UInt64 = 1 << 53

/// How often any number's fraction is one of its ends at random.
let atAnEnd = 1.0 / 8

/// The finite edges, in the contract's order, each the nearest of `T`: the amounts of money binary
/// can't hold (decision 145), then rounding ties and the values printing turns on (decision 157),
/// with `T`'s largest number below 0.5, its least whole number past which only even ones are
/// held, the one after, and its smallest normal number.
func finiteEdges<T: BinaryFloatingPoint>() -> [T] {
  let money: [Double] = [0.1, -0.1, 0.2, -0.2, 0.3, -0.3, 1.15, -1.15, 0.29, -0.29, 4.35, -4.35]
  let ties: [Double] = [0.5, -0.5, 1.5, 2.5, -2.5]
  let evens = T(sign: .plus, exponent: T.Exponent(T.significandBitCount + 1), significand: 1)
  let own: [T] = [T(0.5).nextDown, evens, evens + 2, T.leastNormalMagnitude, T(1.0e7), T(0.001)]
  let shared: [T] = (money + ties).map { edge in T(edge) }
  return shared + own
}

/// NaN, the infinities, -0.0 and the smallest subnormal, in that order (decision 88).
func specialNumbers<T: BinaryFloatingPoint>() -> [T] {
  [.nan, .infinity, -.infinity, -0.0, .leastNonzeroMagnitude]
}

/// A finite number in `[min, max]`: a whole one, one with sixteenths, or any (Java's
/// `DoubleDomain.number`).
func number(_ source: Source, _ min: Double, _ max: Double) -> Double {
  let low = min.rounded(.up)
  let high = max.rounded(.down)
  // A range of one whole number, [0, 1), would draw it a third of the time as the whole kind:
  // it's drawn with sixteenths instead, as their 0, and still shrinks to it.
  let kind = low < high ? source.even(2) : low == high ? 1 + source.even(1) : 2
  if kind < 2 {
    let whole = drawn(source, between: saturated(low), and: saturated(high))
    var value = Double(whole)
    if kind == 1 {
      let fraction = Double(source.even(sixteenths - 1)) / Double(sixteenths)
      value = whole < 0 ? value - fraction : value + fraction
    }
    if (min...max).contains(value) {
      return value
    }
  }
  let ends = [0, fractionUnit]
  let share =
    Double(source.evenOr(fractionUnit, likely: ends, chance: atAnEnd)) / Double(fractionUnit)
  let mixed = min * (1 - share) + max * share
  return Swift.min(Swift.max(mixed, min), max)
}

/// A whole number in `[low, high]`, drawn as `integers()` draws one, without leaning to widths:
/// for a domain that draws whole numbers on its way to its own values.
func drawn(_ source: Source, between low: Int64, and high: Int64) -> Int64 {
  Int64(key: Whole(min: low.key, max: high.key, zero: Int64(0).key).draw(source))
}

/// `value`, a whole number, as an `Int64`, held to its ends where it's past them.
func saturated(_ value: Double) -> Int64 {
  Int64(exactly: value) ?? (value.sign == .minus ? .min : .max)
}
