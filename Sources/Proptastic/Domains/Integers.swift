/// Every `Int`; bound it with `.atLeast(n)`, `.atMost(n)`, `.greaterThan(n)` and `.lessThan(n)`
/// (decision 8). `integers(Int64.self)` names another type.
///
/// A choice of 0 draws the number nearest 0, then they go outwards, the positive before the
/// negative: so a counterexample shrinks toward 0, or the bound nearest it. Both ends are drawn
/// often, and so are the widths where narrowing and overflow break, 127 and 128, 255 and 256 and
/// on up, where they're in range (decision 149).
public func integers() -> Integers<Int> {
  Integers(written: Written(base: "integers()"))
}

/// Every value of the integer type `type`, any of the standard library's from `Int8` to
/// `UInt128`: `integers(UInt8.self)`. `Int` and `UInt` are drawn through 64 bits, and a 128-bit
/// integer takes two choices, the most significant first.
public func integers<T: FixedWidthInteger>(_ type: T.Type) -> Integers<T> {
  Integers(written: Written(base: "integers(\(T.self).self)"))
}

/// Integers of type `T` in a range: made by `integers()`.
public struct Integers<T: FixedWidthInteger>: Domain, Refusing {
  let range: Kept
  let whole: Whole
  let written: Written
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  /// What a domain keeps of what it was told: its ends, and the values it leaves out.
  struct Kept {
    var min: T = .min
    var max: T = .max
    var excluded: [T] = []
    /// Whether it leans to the widths where narrowing and overflow break.
    var widths = true
  }

  init(written: Written) {
    self.init(Kept(), written: written, refusal: nil)
  }

  /// The domain `range` keeps, written as `written`: refused for `refusal`, or where it leaves out
  /// every value.
  private init(_ range: Kept, written: Written, refusal: String?) {
    self.range = range
    self.written = written
    let all = Whole(min: range.min.key, max: range.max.key, zero: T.zero.key)
      .withWidths(range.widths)
    let left = all.without(range.excluded.map(\.key))
    whole = left ?? all
    let none = left == nil ? "proptastic: \(written.said) leaves no value to draw." : nil
    self.refusal = refusal ?? none
  }

  /// The integer at the index the choices give.
  public func draw(_ source: Source) -> T {
    T(key: whole.draw(source))
  }

  /// These integers without the lean to widths: a part of another domain, an address's byte or
  /// a port, whose own edges are its domain's (decision 149).
  package func withoutWidths() -> Self {
    var range = range
    range.widths = false
    return Integers(range, written: written, refusal: refusal)
  }

  /// `bound` or more.
  public func atLeast(_ bound: T) -> Self {
    bounded("atLeast(\(bound))", bound, range.max)
  }

  /// `bound` or less.
  public func atMost(_ bound: T) -> Self {
    bounded("atMost(\(bound))", range.min, bound)
  }

  /// More than `bound`.
  public func greaterThan(_ bound: T) -> Self {
    let word = "greaterThan(\(bound))"
    guard bound != .max else { return beyond(word, "greater than", bound) }
    return bounded(word, bound + 1, range.max)
  }

  /// Less than `bound`.
  public func lessThan(_ bound: T) -> Self {
    let word = "lessThan(\(bound))"
    guard bound != .min else { return beyond(word, "less than", bound) }
    return bounded(word, range.min, bound - 1)
  }

  /// This domain without `values`, each stepped over by its index, so the rest are drawn in the
  /// same order and a shrink never lands on one (decision 92): `.excluding(0)`. An end left out
  /// passes its edge to the next number in on its side, and a value out of range is no matter.
  /// Refused if none is left.
  public func excluding(_ values: T...) -> Self {
    let written = written.then(
      "excluding(\(values.map { value in "\(value)" }.joined(separator: ", ")))")
    var range = range
    range.excluded += values
    return Integers(range, written: written, refusal: refusal)
  }

  /// This domain, refused for `refusal`: a range written with no values in it, `3..<3`.
  func refusing(_ refusal: String) -> Self {
    Integers(range, written: written, refusal: refusal)
  }

  /// This domain from `min` to `max`, said with `word` after it: an empty range refused.
  private func bounded(_ word: String, _ min: T, _ max: T) -> Self {
    let written = written.then(word)
    guard refusal == nil, min <= max else {
      let refusal =
        refusal ?? """
          proptastic: \(written.said) has no values, because \(min) is above \(max).
          Swap the bounds, or drop one:
            \(written.base).atLeast(\(max)).atMost(\(min))
          """
      return Integers(range, written: written, refusal: refusal)
    }
    let bounded = Kept(min: min, max: max, excluded: range.excluded)
    return Integers(bounded, written: written, refusal: nil)
  }

  /// This domain refused for a bound past the type's end: `greaterThan(Int8.max)`.
  private func beyond(_ word: String, _ relation: String, _ bound: T) -> Self {
    let written = written.then(word)
    let refusal =
      refusal
      ?? "proptastic: \(written.said) has no values, because no \(T.self) is \(relation) \(bound)."
    return Integers(range, written: written, refusal: refusal)
  }
}

/// How a domain was written, `integers(Int32.self).atLeast(10)`, for an error to quote, and the
/// call it started from, `integers(Int32.self)`, for the fix it offers.
struct Written {
  let base: String
  let said: String

  init(base: String) {
    self.base = base
    said = base
  }

  private init(base: String, said: String) {
    self.base = base
    self.said = said
  }

  /// This, with `.word` after it.
  func then(_ word: String) -> Written {
    Written(base: base, said: "\(said).\(word)")
  }
}

extension FixedWidthInteger {
  /// An unsigned 128-bit image of the integer that keeps its order: a signed one's top bit
  /// flipped, so the least is key 0.
  var key: UInt128 {
    Self.isSigned
      ? UInt128(bitPattern: Int128(truncatingIfNeeded: self)) ^ signBit
      : UInt128(truncatingIfNeeded: self)
  }

  /// The integer keyed `key`.
  init(key: UInt128) {
    self =
      Self.isSigned
      ? Self(truncatingIfNeeded: Int128(bitPattern: key ^ signBit))
      : Self(truncatingIfNeeded: key)
  }
}

extension Integers: PlainChoosing {
  /// The choices that draw `value`: its index among the numbers left; nil outside them.
  func plainChoices(of value: T) -> [UInt64]? {
    whole.choices(of: value.key)
  }
}
