extension ModelJSON {
  /// A floating point number as Rust's edition writes one to a model, as its `Debug` writes an
  /// `f64`: the fewest digits that read back as it, always with a point or an exponent, as Java
  /// writes a `double`, so it's read back as floating point; in an exponent's form, `1e16` or
  /// `1.5e-5`, below 10⁻⁴ and from 10¹⁶; `NaN`, and `Infinity` as Java spells it.
  static func floating(_ value: Double) -> String {
    if value.isNaN { return "NaN" }
    if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
    let sign = value.sign == .minus ? "-" : ""
    guard value != 0 else { return sign + "0.0" }
    let shortest = Shortest(value.magnitude)
    let magnitude = value.magnitude
    if magnitude < 1e-4 || magnitude >= 1e16 { return sign + shortest.exponential }
    return sign + shortest.decimal
  }
}

/// A number's shortest digits, as Swift's `description` gives them, and the power of ten its first
/// digit stands at: 1234.5 is `12345` at 3.
struct Shortest: Equatable {
  /// Its significant digits, with no zero at either end.
  let digits: [Character]
  /// The power of ten the first digit stands at.
  let exponent: Int

  /// The shortest digits of `magnitude`, a finite number above zero.
  init(_ magnitude: Double) {
    let parts = magnitude.description.split(separator: "e")
    let power = parts.dropFirst().compactMap { part in Int(part) }.first ?? 0
    let mantissa = parts[0].split(separator: ".", omittingEmptySubsequences: false)
    let whole = Array(mantissa[0])
    let all = whole + (mantissa.count > 1 ? Array(mantissa[1]) : [])
    let leading = all.prefix { digit in digit == "0" }.count
    digits = Array(all.dropFirst(leading).reversed().drop { digit in digit == "0" }.reversed())
    exponent = whole.count - 1 - leading + power
  }

  /// `1.5e-5`: the first digit, the rest after a point when there are any, then the exponent.
  var exponential: String {
    let rest = digits.dropFirst()
    return String(digits[0]) + (rest.isEmpty ? "" : "." + String(rest)) + "e\(exponent)"
  }

  /// `1234.5`, `0.001` or `100.0`: the digits with a point among them, a zero after it at least.
  var decimal: String {
    guard exponent >= 0 else {
      return "0." + String(repeating: "0", count: -exponent - 1) + String(digits)
    }
    let padded = digits + Array(repeating: "0", count: max(0, exponent + 1 - digits.count))
    let fraction = padded.dropFirst(exponent + 1)
    return String(padded.prefix(exponent + 1)) + "." + (fraction.isEmpty ? "0" : String(fraction))
  }
}
