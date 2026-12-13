/// A number type a range of which goes where a domain goes, `1...100` or `0.0..<1.0` (decision
/// 10): every standard integer type, `Double` and `Float`.
public protocol Ranged: Comparable {
  /// The domain a range of these becomes: `integers(…)` or `doubles()` bounded by it.
  associatedtype RangeDomain: Domain where RangeDomain.Value == Self

  /// The domain `range` becomes, refused as written where it holds no value.
  static func domain(_ range: WrittenRange<Self>) -> RangeDomain
}

/// A range's ends as written, either left out: `3..<3`, `..<0`, `2...`, so a range that holds no
/// value is refused as written, with the range that holds some.
public struct WrittenRange<Bound: Comparable> {
  let start: Bound?
  let end: Bound?
  /// Whether the end is in the range, `...`, rather than just past it, `..<`.
  let inclusive: Bool

  /// Why this range holds nothing, and the range to write in its place where one is near; nil
  /// where `holds` says it holds something. `noun` names one of its values, `Int` or `size`.
  func refusal(holds: (Self) -> Bool, noun: String) -> (reason: String, fix: Self?)? {
    guard !holds(self) else { return nil }
    let takenIn = WrittenRange(start: start, end: end, inclusive: true)
    // Swift builds no range whose start is past its end, so one with both that holds nothing
    // stops where it starts, `3..<3`.
    if start != nil, let end {
      return ("it stops before \(end), where it starts", takenIn)
    }
    if let end, holds(takenIn) {
      return ("no \(noun) is below \(end)", takenIn)
    }
    return ("no \(noun) is between its bounds", nil)
  }

  /// The refusal of a domain written as this range: `3..<3 has no values`.
  func refusal(holds: (Self) -> Bool, noun: String, as word: (Self) -> String, of kind: String)
    -> String?
  {
    guard let (reason, fix) = refusal(holds: holds, noun: noun) else { return nil }
    let offered = fix.map { range in "\nTake its end in:\n  \(word(range))" } ?? ""
    return "proptastic: \(word(self)) has no \(kind), because \(reason).\(offered)"
  }
}

extension WrittenRange: CustomStringConvertible {
  /// The range as Swift writes it: `1...100`, `0..<n`, `2...`, `...8`, `..<8`.
  public var description: String {
    let start = start.map { start in "\(start)" } ?? ""
    let end = end.map { end in "\(end)" } ?? ""
    return start + (inclusive ? "..." : "..<") + end
  }
}

extension WrittenRange where Bound: FixedWidthInteger {
  /// The integers in this range, refused as written where it holds none.
  func integers() -> Integers<Bound> {
    var domain = Proptastic.integers(Bound.self)
    if let start { domain = domain.atLeast(start) }
    if let end { domain = inclusive ? domain.atMost(end) : domain.lessThan(end) }
    let holds = { (range: Self) in range.holds(least: .min, most: .max) { end in end - 1 } }
    let refusal = refusal(holds: holds, noun: "\(Bound.self)", as: \.description, of: "values")
    return refusal.map(domain.refusing) ?? domain
  }

  /// Whether the range holds a value from `least` to `most`, `below` the value before an end.
  func holds(least: Bound, most: Bound, below: (Bound) -> Bound) -> Bool {
    let min = start ?? least
    guard let end else { return true }
    if !inclusive && end <= least { return false }
    return min <= (inclusive ? end : below(end))
  }
}

extension WrittenRange where Bound: BinaryFloatingPoint {
  /// The numbers in this range, as `base` draws them, refused as written where it holds none.
  func numbers(_ base: Doubles<Bound>) -> Doubles<Bound> {
    var domain = base
    if let start { domain = domain.atLeast(start) }
    if let end { domain = inclusive ? domain.atMost(end) : domain.lessThan(end) }
    let most = Bound.greatestFiniteMagnitude
    let holds = { (range: Self) in
      (range.start ?? -most)
        <= (range.end.map { end in range.inclusive ? end : end.nextDown } ?? most)
    }
    let refusal = refusal(holds: holds, noun: "\(Bound.self)", as: \.description, of: "values")
    return refusal.map(domain.refusing) ?? domain
  }
}

extension ClosedRange: IntoDomain where Bound: Ranged {
  /// It draws its bound's type.
  public typealias Value = Bound

  /// The domain bounded by this range's ends.
  public var asDomain: Bound.RangeDomain {
    Bound.domain(WrittenRange(start: lowerBound, end: upperBound, inclusive: true))
  }
}

extension Range: IntoDomain where Bound: Ranged {
  /// It draws its bound's type.
  public typealias Value = Bound

  /// The domain from this range's start to just before its end.
  public var asDomain: Bound.RangeDomain {
    Bound.domain(WrittenRange(start: lowerBound, end: upperBound, inclusive: false))
  }
}

extension PartialRangeFrom: IntoDomain where Bound: Ranged {
  /// It draws its bound's type.
  public typealias Value = Bound

  /// The domain from this range's start up.
  public var asDomain: Bound.RangeDomain {
    Bound.domain(WrittenRange(start: lowerBound, end: nil, inclusive: true))
  }
}

extension PartialRangeThrough: IntoDomain where Bound: Ranged {
  /// It draws its bound's type.
  public typealias Value = Bound

  /// The domain up to this range's end.
  public var asDomain: Bound.RangeDomain {
    Bound.domain(WrittenRange(start: nil, end: upperBound, inclusive: true))
  }
}

extension PartialRangeUpTo: IntoDomain where Bound: Ranged {
  /// It draws its bound's type.
  public typealias Value = Bound

  /// The domain up to just before this range's end.
  public var asDomain: Bound.RangeDomain {
    Bound.domain(WrittenRange(start: nil, end: upperBound, inclusive: false))
  }
}

extension Int: Ranged {
  /// `integers()` bounded by `range`.
  public static func domain(_ range: WrittenRange<Int>) -> Integers<Int> { range.integers() }
}

extension Int8: Ranged {
  /// `integers(Int8.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<Int8>) -> Integers<Int8> { range.integers() }
}

extension Int16: Ranged {
  /// `integers(Int16.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<Int16>) -> Integers<Int16> { range.integers() }
}

extension Int32: Ranged {
  /// `integers(Int32.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<Int32>) -> Integers<Int32> { range.integers() }
}

extension Int64: Ranged {
  /// `integers(Int64.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<Int64>) -> Integers<Int64> { range.integers() }
}

extension Int128: Ranged {
  /// `integers(Int128.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<Int128>) -> Integers<Int128> {
    range.integers()
  }
}

extension UInt: Ranged {
  /// `integers(UInt.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<UInt>) -> Integers<UInt> { range.integers() }
}

extension UInt8: Ranged {
  /// `integers(UInt8.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<UInt8>) -> Integers<UInt8> { range.integers() }
}

extension UInt16: Ranged {
  /// `integers(UInt16.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<UInt16>) -> Integers<UInt16> {
    range.integers()
  }
}

extension UInt32: Ranged {
  /// `integers(UInt32.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<UInt32>) -> Integers<UInt32> {
    range.integers()
  }
}

extension UInt64: Ranged {
  /// `integers(UInt64.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<UInt64>) -> Integers<UInt64> {
    range.integers()
  }
}

extension UInt128: Ranged {
  /// `integers(UInt128.self)` bounded by `range`.
  public static func domain(_ range: WrittenRange<UInt128>) -> Integers<UInt128> {
    range.integers()
  }
}

extension Double: Ranged {
  /// `doubles()` bounded by `range`.
  public static func domain(_ range: WrittenRange<Double>) -> Doubles<Double> {
    range.numbers(doubles())
  }
}

extension Float: Ranged {
  /// `floats()` bounded by `range`.
  public static func domain(_ range: WrittenRange<Float>) -> Doubles<Float> {
    range.numbers(floats())
  }
}
