/// A drawn whole number of a fixed width as a failure shows it (decision 188): at or near its
/// type's bound by the bound's name, `UInt64.max`, `Int64.min + 2`; within one of a power of two
/// from 2^17 in hex, its digits in capitals and in fours, `0xFFFF_FFFF`; any other in decimal. A
/// number of five digits or fewer is always decimal: no bound past 16 bits is within ``near`` of
/// one, and the least number in hex, `0x1_FFFF`, has six, so an `Int8`'s, a `UInt8`'s, an
/// `Int16`'s and a `UInt16`'s never change. Each form is Swift that reads as the same number, so
/// the pin line still compiles to the value that failed. `PROPTASTIC_NUMBERS=decimal` writes every
/// one in decimal (decision 206).
enum WholeNumbers {
  /// Whether the property running on this task names its numbers, as `PROPTASTIC_NUMBERS` says.
  @TaskLocal static var named = true

  /// How far from its bound a number is still named by it: two digits. The nearest multiple of
  /// 1,000 to any bound of 32 bits or more is 295 from it (`4_294_967_000`), so a number a person
  /// rounded, such as a threshold, prints as they wrote it.
  static let near = 99

  /// The least magnitude written in hex, 2^17 − 1: the first within one of a power of two past
  /// five digits.
  static let leastInHex = 131_071

  /// The widest type whose bounds are written in decimal, as they're of five digits or fewer.
  static let widestInDecimal = 16

  /// `number` as people read it: `UInt64.max`, `Int32.min + 2`, `0xFFFF_FFFF`, `50`, never cast.
  static func shown<Whole: FixedWidthInteger>(_ number: Whole) -> String {
    bound(number) ?? hex(number) ?? String(number)
  }

  /// `number` as Swift source: `UInt64.max`, `Int32.min + 2`, `0xFFFF_FFFF as UInt64`, `50 as
  /// Int64`, or an `Int`'s with no cast, `0x1_0000_0000`, `50`. A bound's name says its type.
  static func source<Whole: FixedWidthInteger>(_ number: Whole) -> String {
    bound(number) ?? cast(hex(number) ?? String(number), Whole.self)
  }

  /// `literal` cast to `type`, `50 as Int64`, but an `Int`'s as it is, as Swift reads a literal.
  private static func cast(_ literal: String, _ type: Any.Type) -> String {
    type == Int.self ? literal : "\(literal) as \(type)"
  }

  /// `Int32.max`, `UInt64.max - 1` or `Int64.min + 2`, for a number within ``near`` of its type's
  /// bound, where the type is wider than 16 bits, its least only where it's signed; nil for any
  /// other.
  private static func bound<Whole: FixedWidthInteger>(_ number: Whole) -> String? {
    guard named, Whole.bitWidth > widestInDecimal else { return nil }
    let (belowMost, under) = Whole.max.subtractingReportingOverflow(number)
    if !under && belowMost <= near {
      return "\(Whole.self).max" + (belowMost == 0 ? "" : " - \(belowMost)")
    }
    // an unsigned type's least is 0, which is written as it is
    let (aboveLeast, over) = number.subtractingReportingOverflow(Whole.min)
    if Whole.isSigned && !over && aboveLeast <= near {
      return "\(Whole.self).min" + (aboveLeast == 0 ? "" : " + \(aboveLeast)")
    }
    return nil
  }

  /// `0x1_FFFF`, `0x1_0000_0000` or `-0x8000_0001`, for a number within one of a power of two: all
  /// ones, the high bit, or one past it, from 2^17 − 1, ``leastInHex``; nil for any other.
  private static func hex<Whole: FixedWidthInteger>(_ number: Whole) -> String? {
    let magnitude = number.magnitude
    guard named, magnitude >= leastInHex else { return nil }
    let nearPower = [magnitude, magnitude &+ 1, magnitude &- 1].contains { near in
      near.nonzeroBitCount == 1
    }
    guard nearPower else { return nil }
    let sign = magnitude == number ? "" : "-"
    return sign + "0x" + grouped(String(magnitude, radix: 16, uppercase: true))
  }

  /// `digits` with an underscore between each four from the right: `1_0000_0000`.
  private static func grouped(_ digits: String) -> String {
    var groups: [Substring] = []
    var rest = Substring(digits)
    while !rest.isEmpty {
      groups.insert(rest.suffix(4), at: 0)
      rest = rest.dropLast(4)
    }
    return groups.joined(separator: "_")
  }
}
