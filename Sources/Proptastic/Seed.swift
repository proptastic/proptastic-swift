/// The number every random try of a property is drawn from, printed and read as `0x` and hex
/// digits, as a failure prints it: `0x5eed` (decision 11).
public struct Seed: Hashable, Sendable, CustomStringConvertible {
  /// The seed's 64 bits.
  public let value: UInt64

  /// The seed with these 64 bits.
  public init(_ value: UInt64) {
    self.value = value
  }

  /// A seed as text: `0x` (or `0X`) and 1 to 16 hex digits, with space around it allowed; nil
  /// for anything else, a bare number included.
  public init?(parsing text: String) {
    let said = text.trimmingWhitespace()
    let digits = said.dropFirst(2)
    guard said.hasPrefix("0x") || said.hasPrefix("0X"), Self.hexDigitsOnly(digits),
      let value = UInt64(digits, radix: 16)
    else { return nil }
    self.value = value
  }

  /// The seed as a failure prints it: `0x5eed`.
  public var description: String { "0x" + String(value, radix: 16) }
}

extension Seed {
  /// What a bad seed's error says: what was given, why it isn't a seed, and the line to use:
  /// the line `rerun` writes, given the seed meant, which runs the property again with it, where
  /// the host can be told; else the variable alone. `where` names what gave it, as
  /// `PROPTASTIC_SEED`.
  static func refusal(
    of said: String, where place: String, rerun: (String) -> String? = { _ in nil }
  ) -> String {
    let fix = hexDigitsOnly(Substring(said)) ? "0x" + said.lowercased() : "0x5eed"
    var out = "proptastic: \(place) is \(said.isEmpty ? "empty" : said), which isn't a seed."
    out += " Seeds are 0x and hex digits, as failures print them.\n  "
    out += rerun(fix) ?? "\(Setting.seed.variable)=\(fix)"
    if decimalDigitsOnly(said), let decimal = UInt64(said) {
      out += "\n  (or \(Seed(decimal)), if \(said) was decimal)"
    }
    return out
  }

  /// 1 to 16 of `0`–`9`, `a`–`f` and `A`–`F`: no sign, no other script's digits.
  static func hexDigitsOnly(_ said: Substring) -> Bool {
    (1...16).contains(said.count) && said.allSatisfy { $0.isASCII && $0.isHexDigit }
  }

  /// 1 to 19 of `0`–`9`, which always fit 64 bits.
  static func decimalDigitsOnly(_ said: String) -> Bool {
    (1...19).contains(said.count) && said.allSatisfy { ("0"..."9").contains($0) }
  }
}

extension String {
  /// The text without the spaces, tabs and line ends around it.
  func trimmingWhitespace() -> String {
    let start = firstIndex { !$0.isWhitespace } ?? endIndex
    let end = lastIndex { !$0.isWhitespace }.map(index(after:)) ?? start
    return String(self[start..<max(start, end)])
  }
}
