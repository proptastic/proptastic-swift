/// A finite `Double` or `Float` as the javadoc of JDK 19 and later specifies `Double.toString`
/// and `Float.toString`, in every edition (decision 195): `1.0E-5`, not Swift's `1e-05`; `1.0E-4`
/// and `1.0E7`, not `0.0001` and `10000000.0`; the least double `4.9E-324`, not `5e-324`.
///
/// The digits are those of the decimals that read back as the value, the fewest, or one or two
/// where one would do, and of those the closest, the even on a tie. Swift's `description` already
/// writes the closest of the fewest, the even on a tie, so its digits are kept but where they're
/// one: then the value's nearest decimal of two significant digits is taken instead, which always
/// reads back as the value (the tests' goldens hold it). The layout is Java's: written out from
/// 10^-3 up to 10^7, at least one digit after the point, and else in E notation.
struct JavaDecimal: Equatable {
  /// The decimal's digits as a whole number, never a multiple of 10 but for 0.
  let significand: UInt64
  /// The power of ten the significand is multiplied by.
  let exponent: Int

  /// `whole` × 10^`power`, its significand's trailing zeros moved into its exponent.
  init(_ whole: UInt64, times10ToThe power: Int) {
    var significand = whole
    var exponent = power
    while significand % 10 == 0 && significand != 0 {
      significand /= 10
      exponent += 1
    }
    self.significand = significand
    self.exponent = exponent
  }

  /// The decimal a Swift `description` of a finite, positive value writes, `1e-05`, `0.0001`,
  /// `1.0` or `2.4414062e-04`: its digits, the point aside, and its power of ten after the `e`.
  init(description: String) {
    let parts = description.split(separator: "e")
    let point = parts[0].split(separator: ".", omittingEmptySubsequences: false)
    let fraction = point.count > 1 ? point[1] : ""
    let power = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    self.init(UInt64(point[0] + fraction) ?? 0, times10ToThe: power - fraction.count)
  }

  /// `value`, finite, as Java prints it: `0.0`, `-0.0`, `-1.5`, `1.0E-5`, `9.9E-324`.
  static func text<Real: BinaryFloatingPoint & LosslessStringConvertible>(_ value: Real) -> String {
    let sign = value.sign == .minus ? "-" : ""
    guard value != 0 else { return sign + "0.0" }
    return sign + chosen(value.magnitude).text
  }

  /// The decimal Java writes for `magnitude`, finite and positive: Swift's shortest, or, where
  /// that is of one digit, the nearest of two.
  static func chosen<Real: BinaryFloatingPoint & LosslessStringConvertible>(
    _ magnitude: Real
  ) -> JavaDecimal {
    let shortest = JavaDecimal(description: magnitude.description)
    return shortest.significand <= 9 ? twoDigits(magnitude, near: shortest) : shortest
  }

  /// The decimal of at most two significant digits nearest `magnitude`, whose shortest decimal is
  /// `shortest`, of one digit. That decimal is in `magnitude`'s decade: from `shortest`'s power of
  /// ten, or the one below where `magnitude` is under it. Of the 91 steps of a tenth of the
  /// decade, 10 to 100, the last whose midpoint with the step before isn't above `magnitude`.
  static func twoDigits<Real: BinaryFloatingPoint>(
    _ magnitude: Real, near shortest: JavaDecimal
  ) -> JavaDecimal {
    let exact = Exact(magnitude)
    let under = exact.isBelow(1, times10ToThe: shortest.exponent)
    let step = shortest.exponent - (under ? 2 : 1)
    var low: UInt64 = 10
    var high: UInt64 = 100
    while low < high {
      let middle = (low + high) / 2
      if exact.isBelow(middle * 10 + 5, times10ToThe: step - 1) {
        high = middle
      } else {
        low = middle + 1
      }
    }
    return JavaDecimal(low, times10ToThe: step)
  }

  /// The decimal as Java lays it out: `0.001`, `9999999.0` and `0.30000000000000004` written
  /// out, at least one digit after the point; `1.0E-4`, `1.0E7` and `9.9E-323` in E notation.
  var text: String {
    let digits = String(significand)
    let power = digits.count + exponent - 1
    guard power >= -3 && power < 7 else {
      let rest = digits.dropFirst()
      return "\(digits.prefix(1)).\(rest.isEmpty ? "0" : rest)E\(power)"
    }
    guard power >= 0 else { return "0." + String(repeating: "0", count: -power - 1) + digits }
    let padded = digits + String(repeating: "0", count: max(0, power + 1 - digits.count))
    let fraction = padded.dropFirst(power + 1)
    return "\(padded.prefix(power + 1)).\(fraction.isEmpty ? "0" : fraction)"
  }
}

/// A finite, positive binary floating-point value as a whole number times a power of two, to
/// compare with a decimal exactly.
struct Exact {
  /// The value's significand, its implicit bit included where it's normal.
  let significand: UInt64
  /// The power of two the significand is multiplied by.
  let exponent: Int

  /// `value`, finite and positive, exactly.
  init<Real: BinaryFloatingPoint>(_ value: Real) {
    let width = Real.significandBitCount
    let field = Int(value.exponentBitPattern)
    let implicit: UInt64 = field == 0 ? 0 : 1 << width
    significand = UInt64(value.significandBitPattern) | implicit
    let bias = (1 << (Real.exponentBitCount - 1)) - 1
    exponent = max(field, 1) - bias - width
  }

  /// Whether the value is below `whole` × 10^`power`, worked in whole numbers: each side's
  /// negative power moved to the other side as a positive one.
  func isBelow(_ whole: UInt64, times10ToThe power: Int) -> Bool {
    var value = Natural(significand)
    var decimal = Natural(whole)
    value.multiply(by: 2, times: max(exponent, 0))
    decimal.multiply(by: 2, times: max(-exponent, 0))
    decimal.multiply(by: 10, times: max(power, 0))
    value.multiply(by: 10, times: max(-power, 0))
    return value < decimal
  }
}

/// A whole number of any size, as many 32-bit digits as it needs, the least first: as large as
/// `Exact` needs to compare the least double, 2^-1074, with a decimal.
struct Natural: Comparable {
  /// The digits in base 2^32, the least first, with no zero digit at the top.
  private(set) var digits: [UInt32]

  /// `value` as a natural.
  init(_ value: UInt64) {
    digits = [UInt32(truncatingIfNeeded: value), UInt32(truncatingIfNeeded: value >> 32)]
    while digits.last == 0 { digits.removeLast() }
  }

  /// Multiplies this by `factor`, `times` times.
  mutating func multiply(by factor: UInt32, times: Int) {
    for _ in 0..<times {
      var carry: UInt64 = 0
      for index in digits.indices {
        let product = UInt64(digits[index]) * UInt64(factor) + carry
        digits[index] = UInt32(truncatingIfNeeded: product)
        carry = product >> 32
      }
      if carry != 0 { digits.append(UInt32(carry)) }
    }
  }

  /// Whether `left` is less than `right`: the one with fewer digits, or the first digit from the
  /// top where they differ.
  static func < (left: Natural, right: Natural) -> Bool {
    left.ordered.lexicographicallyPrecedes(right.ordered)
  }

  /// How many digits it has, then its digits from the top: compared in order, as its value is.
  private var ordered: [UInt64] {
    [UInt64(digits.count)] + digits.reversed().map { digit in UInt64(digit) }
  }
}
