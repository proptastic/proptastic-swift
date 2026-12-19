import Foundation

/// The most places after the point unless `.places(n)` says.
let defaultPlaces = 10

/// The most places a `Decimal` holds after the point: its exponent goes down to -128.
let mostPlaces = 128

/// The kinds of edge, in the order a choice picks them: zero at the most places, a tie, the
/// value's digits at the most places, the value at one place more (decision 82); a tie further
/// along, just below a tie, a negative tie, and the value's digits at a scale of -2 (decision 158).
let edgeKinds: UInt64 = 8

/// The kind of edge that's a tie further along, whose place is a choice of its own.
let furtherTie: UInt64 = 4

/// An exact decimal as Java's `BigDecimal` holds one: a whole number and the places after the
/// point, so `1.0` and `1.00` are told apart until they're a `Decimal`, which keeps one of them.
struct Scaled: Equatable, CustomStringConvertible {
  let unscaled: Int128
  let scale: Int

  /// As a `Decimal`, which keeps its value but not its places: `1.00` is `1`.
  var decimal: Decimal {
    // The significand's sign is the value's: a `Decimal`'s sign and its significand's combine.
    Decimal(
      sign: .plus, exponent: -scale, significand: Decimal(Int64(truncatingIfNeeded: unscaled)))
  }

  /// As Java's `BigDecimal` writes it, its places kept: `0.00`, `-1.25`.
  var description: String {
    let digits = padded(unscaled.magnitude, scale + 1)
    let point = digits.index(digits.endIndex, offsetBy: -scale)
    let fraction = scale == 0 ? "" : ".\(digits[point...])"
    return "\(unscaled < 0 ? "-" : "")\(digits[..<point])\(fraction)"
  }
}

/// One end of a range of decimals: a value, and whether it's in the range.
struct End {
  let value: Decimal
  let inclusive: Bool

  /// Its value at `scale` places as an unscaled whole number, rounded into the range, up for a
  /// `lower` end and down for an upper; past 128 bits, at one of their ends or wrapped past it,
  /// which is past 64 bits too.
  func scaled(_ scale: Int, lower: Bool) -> Int128 {
    let digits = Int128(value.significand.description) ?? .max
    let mantissa = value.sign == .minus ? -digits : digits
    let more = scale + value.exponent
    let digitsAt = saturated(mantissa, times: power(max(more, 0)))
    let (whole, exact) = rounded(digitsAt, power(max(-more, 0)) ?? .max, up: lower)
    guard exact && !inclusive else { return whole }
    return lower ? whole &+ 1 : whole &- 1
  }
}

/// 10 to the `exponent`, nil past 128 bits.
func power(_ exponent: Int) -> Int128? {
  var result: Int128 = 1
  for _ in 0..<exponent {
    let (next, overflow) = result.multipliedReportingOverflow(by: 10)
    guard !overflow else { return nil }
    result = next
  }
  return result
}

/// `value` times `factor`, held at 128 bits' ends past them; a factor past 128 bits is past them.
private func saturated(_ value: Int128, times factor: Int128?) -> Int128 {
  let (product, overflow) = value.multipliedReportingOverflow(by: factor ?? .max)
  // The end on value's side: all ones shifted down from its sign flip the largest to the least.
  return overflow ? .max ^ (value >> 127) : product
}

/// `value` over `divisor`, rounded down, or up where `up`, and whether it divides exactly.
private func rounded(_ value: Int128, _ divisor: Int128, up: Bool) -> (Int128, Bool) {
  let floor = floorDivision(value, divisor)
  let exact = value.isMultiple(of: divisor)
  return (up && !exact ? floor + 1 : floor, exact)
}

/// Exact decimals, Foundation's `Decimal`: `decimals().atLeast(0).places(2)` for an amount in
/// cents. Each is drawn as its places after the point, from 0 to `.places(n)`'s most, 10 unless
/// said, then its unscaled whole number in one 64-bit choice, from 0 outwards as integers are; so
/// a counterexample shrinks toward fewer places, then toward zero, or the bound nearest it.
///
/// About one try in five is an edge: zero at the most places, a tie halfway between two values,
/// the drawn value's digits at the most places, the drawn value at one place more, a tie at a
/// place further along, `1.2005` from `1.2`, or just below one, `1.2499`, a negative tie, `-1.25`,
/// or the value's digits a hundred times over, `1200` from `1.2` (decisions 82 and 158). A
/// `Decimal` keeps a value, not its places, so `1.0` and `1.00` are drawn as one.
///
/// ```swift
/// await forAll(decimals(), decimals()).check { first, second in
///   #expect(first + second == second + first)
/// }
/// ```
public func decimals() -> Decimals {
  Decimals(Decimals.Kept(), written: Written(base: "decimals()"), refusal: nil)
}

/// Exact decimals, Foundation's `Decimal`: made by `decimals()`.
public struct Decimals: Domain, Refusing {
  let kept: Kept
  let written: Written
  let shape: Shape
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  /// What a domain keeps of what it was told: its ends, and its most places.
  struct Kept {
    var low: End?
    var high: End?
    var places = defaultPlaces
  }

  init(_ kept: Kept, written: Written, refusal: String?) {
    self.kept = kept
    self.written = written
    var shape = Shape.unbounded
    var reason = refusal
    do throws(Refused) {
      shape = try Shape(kept, said: written.said)
    } catch {
      reason = reason ?? error.reason
    }
    self.shape = shape
    self.refusal = reason
  }

  /// The value the choices give, as a `Decimal`.
  public func draw(_ source: Source) -> Decimal {
    shape.draw(source).decimal
  }

  /// `value` or more.
  public func atLeast(_ value: Decimal) -> Self {
    bounded("atLeast", value) { kept in kept.low = End(value: value, inclusive: true) }
  }

  /// `value` or less.
  public func atMost(_ value: Decimal) -> Self {
    bounded("atMost", value) { kept in kept.high = End(value: value, inclusive: true) }
  }

  /// More than `value`.
  public func greaterThan(_ value: Decimal) -> Self {
    bounded("greaterThan", value) { kept in kept.low = End(value: value, inclusive: false) }
  }

  /// Less than `value`.
  public func lessThan(_ value: Decimal) -> Self {
    bounded("lessThan", value) { kept in kept.high = End(value: value, inclusive: false) }
  }

  /// At most `most` places after the point, `.places(2)` for cents; refused below 0 or past 128,
  /// the most a `Decimal` holds.
  ///
  /// ```swift
  /// await forAll(decimals().atLeast(0).places(2)).check { amount in
  ///   var cents = amount * 100
  ///   var whole = Decimal()
  ///   NSDecimalRound(&whole, &cents, 0, .plain)
  ///   #expect(whole == cents)
  /// }
  /// ```
  public func places(_ most: Int) -> Self {
    var kept = kept
    kept.places = most
    return Decimals(kept, written: written.then("places(\(most))"), refusal: refusal)
  }

  /// These decimals with a bound `word(value)` set by `set`.
  private func bounded(_ word: String, _ value: Decimal, _ set: (inout Kept) -> Void) -> Self {
    var kept = kept
    set(&kept)
    return Decimals(kept, written: written.then("\(word)(\(value))"), refusal: refusal)
  }
}
