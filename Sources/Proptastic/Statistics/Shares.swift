import Foundation

/// Shares and chances as the statistics and `require` write them, digit for digit as the Java and
/// Rust editions do: a share to three figures, `9.08`; a percentage to one place, `71.0`; and a
/// chance as one in so many, `2,100`, rounded down so it never overstates how rare.
enum Shares {
  /// A share as a percentage to three figures, rounded half up from the share's exact value, with
  /// no trailing zeros: 0.029513 is `2.95`, 0.1 is `10`, as Java's `BigDecimal` rounds it.
  static func exact(_ share: Double) -> String {
    // Thirty places past the first digit, far more than a double's own: the share exactly.
    let scientific = String(format: "%.30e", share * 100).split(separator: "e")
    let digits = Array(scientific[0].utf8.filter { byte in byte != UInt8(ascii: ".") })
    let kept = digits.prefix(3).reduce(0) { number, digit in number * 10 + Int(digit - 48) }
    let rounded = kept + (digits[3] >= UInt8(ascii: "5") ? 1 : 0)
    return HowSure.plain(rounded, power(of: scientific[1]) - 2)
  }

  /// A number to one place, `71.0`, rounded half up from its shortest form, as Java's `%.1f`
  /// rounds it: 0.25 is `0.3`.
  static func onePlace(_ value: Double) -> String {
    let (digits, power) = shortest(value)
    let tenths = shifted(digits, by: power - (String(digits).count - 1) + 1)
    return "\(tenths / 10).\(tenths % 10)"
  }

  /// How many times `1 / chance` is, to two figures with thousands grouped, rounded down: 1/2,150
  /// is `2,100`, and 1e-9 is `1,000,000,000`. As Java reads the chance, from its shortest form.
  static func times(_ chance: Double) -> String {
    let (digits, power) = shortest(chance)
    var two = (0...String(digits).count).reduce(UInt64(1)) { tens, _ in tens * 10 } / digits
    var shift = -power - 2
    if two >= 100 {
      two /= 10
      shift += 1
    }
    let whole = shift < 0 ? String(two / 10) : String(two) + String(repeating: "0", count: shift)
    return groupedDigits(whole)
  }

  /// The power of ten an exponent such as `-02` or `+16` says, its sign first.
  private static func power(of exponent: Substring) -> Int {
    let magnitude = exponent.utf8.dropFirst().reduce(0) { number, digit in
      number * 10 + Int(digit - 48)
    }
    return exponent.hasPrefix("-") ? -magnitude : magnitude
  }

  /// A positive number's shortest form, as Swift writes it, `71.0` or `1e-09`: its significant
  /// digits as a whole number, and the power of ten of the first.
  static func shortest(_ value: Double) -> (digits: UInt64, power: Int) {
    let parts = "\(value)".split(separator: "e")
    let exponent = parts.count > 1 ? power(of: parts[1]) : 0
    let halves = parts[0].split(separator: ".", omittingEmptySubsequences: false)
    let whole = halves[0]
    let all = whole + (halves.count > 1 ? halves[1] : "")
    let leading = all.prefix { digit in digit == "0" }.count
    let significant = all.dropFirst(leading).reversed().drop { digit in digit == "0" }.reversed()
    guard let digits = UInt64(String(significant)) else { return (0, 0) }
    return (digits, whole.count - 1 - leading + exponent)
  }

  /// `digits` times ten to the `power`, rounded half up to a whole number.
  private static func shifted(_ digits: UInt64, by power: Int) -> UInt64 {
    if power >= 0 {
      return (0..<power).reduce(digits) { number, _ in number * 10 }
    }
    // A double's shortest form has at most 17 digits: past them, nothing is left but zero.
    let unit = (0..<min(-power, 19)).reduce(UInt64(1)) { tens, _ in tens * 10 }
    let (kept, rest) = digits.quotientAndRemainder(dividingBy: unit)
    return kept + (rest >= unit - rest ? 1 : 0)
  }

  /// Digits with their thousands grouped: `1,234,567`.
  static func groupedDigits(_ digits: String) -> String {
    var out = ""
    for (index, digit) in digits.enumerated() {
      if index > 0, (digits.count - index) % 3 == 0 { out.append(",") }
      out.append(digit)
    }
    return out
  }
}
