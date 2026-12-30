/// A replay token, a counterexample in one word (the contract's `counterexamples.tokens`,
/// decision 226): `pt1_50f2b393_1_0_1_z3`. `pt1` is its form; then the check, the 8 hex digits of
/// a new counterexample's id; then each choice's value without its bound, a run of zeros written
/// once, `z3`; and the tz database's version when the input drew a region zone, `tz2026e`. It's
/// all lower-case letters, digits and `_`, so no shell needs it quoted and a double click selects
/// it whole.
///
/// A replay draws each choice under the test's own domains, which give back the bounds, so the
/// check, made of the choices with their bounds, says whether they're the domains the token was
/// made under.
struct Token: Equatable, Sendable, CustomStringConvertible {
  /// The most choices a token holds: past any try's, and a short word can't ask for more memory.
  static let mostChoices = 1_000_000
  /// How a token of this form starts.
  private static let form = "pt1_"
  /// The longest tz database's version a token holds.
  private static let longestVersion = 20

  /// 8 lower-case hex digits.
  private let check: String
  /// Each choice's value.
  private let values: [UInt64]
  /// The tz database its input was made under; nil when it drew no region zone.
  let tzdb: String?

  /// The token for the input `choices` draw of the property whose exact id is `property`, made
  /// under the tz database `tzdb`, left out where it isn't a version a token can hold; nil for more
  /// choices than a token holds.
  init?(of property: String, _ choices: Choices, tzdb: String?) {
    guard choices.choices.count <= Self.mostChoices else { return nil }
    check = Self.check(property, choices.choices)
    values = choices.choices.map(\.value)
    self.tzdb = tzdb.flatMap { version in Self.isVersion(Substring(version)) ? version : nil }
  }

  /// Reads a token exactly as it's written; nil for anything else.
  init?(parsing said: String) {
    guard said.hasPrefix(Self.form) else { return nil }
    var words = said.dropFirst(Self.form.count)
      .split(separator: "_", omittingEmptySubsequences: false)
    let check = words.removeFirst()
    guard check.utf8.count == 8, check.utf8.allSatisfy(Self.isHex) else { return nil }
    var tzdb: String?
    if let last = words.last, last.hasPrefix("tz") {
      guard Self.isVersion(last.dropFirst(2)) else { return nil }
      tzdb = String(last.dropFirst(2))
      words.removeLast()
    }
    guard let values = Self.values(words) else { return nil }
    self.check = String(check)
    self.values = values
    self.tzdb = tzdb
    // One way to write each: every run of zeros is written as one.
    guard description == said else { return nil }
  }

  /// The values `words` hold, `7` or `z3`; nil where one isn't either, or there are more than a
  /// token holds.
  private static func values(_ words: [Substring]) -> [UInt64]? {
    var values: [UInt64] = []
    for word in words {
      let zeros = word.hasPrefix("z")
      guard let number = Choices.number(zeros ? word.dropFirst() : word) else { return nil }
      let more = zeros ? number : 1
      guard more <= UInt64(mostChoices - values.count) else { return nil }
      values += Array(repeating: zeros ? 0 : number, count: Int(more))
    }
    return values
  }

  /// Whether `said` means to be a token, of this form or a later one, whole or not: `pt`, digits
  /// and `_`.
  static func looksLike(_ said: String) -> Bool {
    guard said.hasPrefix("pt") else { return false }
    let rest = said.dropFirst(2).drop { digit in ("0"..."9").contains(digit) }
    return rest.hasPrefix("_") && !said.hasPrefix("pt_")
  }

  /// The choices to replay, each with no bound: the domains that draw them give it.
  var choices: Choices { Choices(values.map { value in Choice(value: value, bound: .max) }) }

  /// How many choices it holds.
  var count: Int { values.count }

  /// Whether the property whose exact id is `property` drew this token's input: `drawn` starts
  /// with its choices, and with their bounds they make its check. A stateful run may draw past
  /// them, where the run that failed stopped.
  func fits(_ property: String, _ drawn: [Choice]) -> Bool {
    drawn.count >= count && Self.check(property, Array(drawn.prefix(count))) == check
  }

  /// Whether `drawn`, a try's choices so far, are this token's as far as both go.
  func starts(as drawn: [Choice]) -> Bool {
    zip(values, drawn).allSatisfy { value, choice in value == choice.value }
  }

  /// The token as an error names it, however long: its form and check, `pt1_50f2b393_…`.
  var shown: String { Self.form + check + (values.isEmpty ? "" : "_…") }

  /// The token whole.
  var description: String {
    var words = [Self.form + check]
    var zeros = 0
    // Ends a run of zeros: one alone is written as it is.
    func endZeros() {
      if zeros > 0 { words.append(zeros == 1 ? "0" : "z\(zeros)") }
      zeros = 0
    }
    for value in values {
      guard value != 0 else {
        zeros += 1
        continue
      }
      endZeros()
      words.append(String(value))
    }
    endZeros()
    if let tzdb { words.append("tz" + tzdb) }
    return words.joined(separator: "_")
  }

  /// The check: the 8 hex digits of the id a counterexample with `choices` is given when it's first
  /// saved for `property`.
  private static func check(_ property: String, _ choices: [Choice]) -> String {
    String(Names.counterexampleID(of: property, Choices(choices).description).dropFirst())
  }

  private static func isHex(_ digit: UInt8) -> Bool {
    (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(digit)
      || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains(digit)
  }

  private static func isVersion(_ version: Substring) -> Bool {
    (1...longestVersion).contains(version.utf8.count)
      && version.utf8.allSatisfy { digit in
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(digit)
          || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(digit)
      }
  }
}
