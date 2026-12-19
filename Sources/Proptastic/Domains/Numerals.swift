/// How often a numeral is one of its edges: one try in 8, as every format's.
let numeralEdgeChance = 1.0 / 8

/// How often a plain numeral has a point and digits after it.
let numeralFractionChance = 1.0 / 4

/// The most digits after a point.
let mostFractionDigits: UInt64 = 3

/// Where parsers disagree, in the contract's order: a sign or a point alone; a point with no digit
/// on one side; a negative zero; a leading zero, octal to some; an exponent; hex in either case
/// and past `Int32.max`; Java's long suffix; the words float parsers take; padding a trim would
/// take; the digit separators source code allows and a parse doesn't; and digits other than
/// ASCII's, which `Character.isNumber` calls numbers and `Int(_:)` refuses.
let numeralEdges = [
  "-", "+", ".", "1.", ".5", "-0", "00", "1e5", "0x1F", "0X80000000", "1L", "NaN", "Infinity",
  " 1 ", "1_000", "\u{661}\u{662}\u{663}", "\u{ff11}", "\u{b2}",
]

/// Text that looks like a number, as a `String`, for code that parses one (decision 154). Plainly,
/// a whole number drawn as `integers(Int64.self)` draws it, written in decimal, `-` before a
/// negative, then one try in 4 a point and one to three digits, so a failure shrinks toward
/// `"0"`. One try in 8 it's an edge instead, each as likely: `-`, `+`, `.`, `1.`, `.5`, `-0`,
/// `00`, `1e5`, `0x1F`, `0X80000000`, `1L`, `NaN`, `Infinity`, ` 1 ` (a space either side),
/// `1_000`, `١٢٣` (Arabic-Indic digits), `１` (fullwidth) and `²`: where `Int(_:)`,
/// `Double(_:)` and a hand-written parser disagree. An edge shrinks among the edges, toward `-`.
///
/// ```swift
/// await forAll(numerals()).check { text in
///   if let whole = Int(text) { #expect(Double(text) == Double(whole)) }
/// }
/// ```
public func numerals() -> Numerals {
  Numerals()
}

/// Text that looks like a number: made by `numerals()`.
public struct Numerals: Domain {
  /// The whole number a plain numeral starts with.
  let whole = integers(Int64.self)

  /// Whether it's an edge, and which; or the whole number, whether a point follows, how many
  /// digits after it, less one, and each digit.
  public func draw(_ source: Source) -> String {
    // No edge is text the plain path draws, so an edge shrinks among the edges alone.
    if source.edge(numeralEdgeChance) {
      return numeralEdges[Int(source.even(UInt64(numeralEdges.count - 1)))]
    }
    var text = String(whole.draw(source))
    if source.flag(numeralFractionChance) {
      text += "."
      let digits = 1 + source.choice(mostFractionDigits - 1)
      for _ in 0..<digits {
        text += String(source.choice(9))
      }
    }
    return text
  }
}
