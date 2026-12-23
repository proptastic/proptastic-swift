import Proptastic

/// Luhn numbers, as a payment card's: 12 to 19 digits, the last the Luhn check digit of the rest.
/// A counterexample shrinks to `"000000000000"`.
///
/// ```swift
/// // The Luhn check: from the right, every second digit doubled, less 9 past 9, and the sum a
/// // multiple of 10.
/// func passesLuhn(_ number: String) -> Bool {
///   let digits = number.reversed().compactMap(\.wholeNumberValue)
///   let sum = digits.enumerated().reduce(0) { sum, digit in
///     let doubled = digit.offset % 2 == 1 ? digit.element * 2 : digit.element
///     return sum + (doubled > 9 ? doubled - 9 : doubled)
///   }
///   return sum % 10 == 0
/// }
///
/// await forAll(luhnNumbers()).check { card in #expect(passesLuhn(card)) }
/// ```
public func luhnNumbers() -> Identifiers {
  Identifiers(identifier: .luhn, isMistyped: false)
}

/// IBANs, with no spaces: a country, the two check digits of ISO 13616's mod 97, then the
/// country's account number, its BBAN, in its own format of digits, capital letters or either.
/// The countries are those whose BBAN has no national check digit of its own, so a validator that
/// checks one has nothing to refuse: DE, GB, NL, AT, IE, CH, DK and LU. A counterexample shrinks
/// to the country with the fewest characters to draw, `"NL54AAAA0000000000"`, unless it lowers to
/// German first: shrinking raises a choice only as one before it drops, and the country comes
/// first, so that one stops at `"DE36000000000000000000"`.
///
/// ```swift
/// await forAll(ibans()).check { iban in
///   #expect(iban.prefix(2).allSatisfy { letter in letter.isUppercase })
///   #expect((15...34).contains(iban.count))
/// }
/// ```
public func ibans() -> Identifiers {
  Identifiers(identifier: .iban, isMistyped: false)
}

/// ISINs: a country (US, GB, DE, FR, JP, CH, or XS, an international one), nine letters or
/// digits, then the Luhn check digit of the whole with each letter as its number, A as 10.
///
/// ```swift
/// await forAll(isins()).check { isin in
///   #expect(isin.count == 12)
///   #expect(isin.last?.wholeNumberValue != nil)
/// }
/// ```
public func isins() -> Identifiers {
  Identifiers(identifier: .isin, isMistyped: false)
}

/// ISBN-13s, with no hyphens: 978 or 979, nine digits, then the check digit, the digits weighted
/// 1 and 3. A counterexample shrinks to `"9780000000002"`.
///
/// ```swift
/// await forAll(isbns()).check { isbn in
///   let digits = isbn.compactMap(\.wholeNumberValue)
///   let weighted = digits.enumerated().reduce(0) { sum, digit in
///     sum + digit.element * (digit.offset % 2 == 0 ? 1 : 3)
///   }
///   #expect(digits.count == 13 && weighted % 10 == 0)
/// }
/// ```
public func isbns() -> Identifiers {
  Identifiers(identifier: .isbn, isMistyped: false)
}

/// Identifiers with a check, as `String`s (decision 98): made by `luhnNumbers()`, `ibans()`,
/// `isins()` and `isbns()`, each valid, or each a character off with `.mistyped()`, so both sides
/// of a validator are drawn. Each is a body drawn by construction, then its check, computed from
/// it, so every value passes its check, as does every value a failure shrinks to: a filter on a
/// check would throw away nine draws in ten.
///
/// ```swift
/// // ISO 13616's check: the first four characters moved to the end, each letter as its number,
/// // A as 10, and the whole mod 97 is 1.
/// func isValidIBAN(_ iban: String) -> Bool {
///   let moved = iban.dropFirst(4) + iban.prefix(4)
///   let remainder = moved.reduce(0) { remainder, character in
///     let value = Int(String(character), radix: 36) ?? 0
///     return (remainder * (value < 10 ? 10 : 100) + value) % 97
///   }
///   return remainder == 1
/// }
///
/// await forAll(ibans()).check { iban in #expect(isValidIBAN(iban)) }
/// await forAll(ibans().mistyped()).check { iban in #expect(!isValidIBAN(iban)) }
/// ```
public struct Identifiers: Domain {
  /// Which identifier it draws.
  let identifier: Identifier
  /// Whether each is a character off.
  let isMistyped: Bool

  /// Each identifier with one character typed wrong, a digit for another digit or a letter for
  /// another letter, which its check catches: what a validator must refuse. It's drawn valid,
  /// then a place and how far along its alphabet to change it, so it shrinks toward a change at
  /// the first character to the next one.
  ///
  /// ```swift
  /// // The Luhn check: from the right, every second digit doubled, less 9 past 9, and the sum a
  /// // multiple of 10.
  /// func passesLuhn(_ number: String) -> Bool {
  ///   let digits = number.reversed().compactMap(\.wholeNumberValue)
  ///   let sum = digits.enumerated().reduce(0) { sum, digit in
  ///     let doubled = digit.offset % 2 == 1 ? digit.element * 2 : digit.element
  ///     return sum + (doubled > 9 ? doubled - 9 : doubled)
  ///   }
  ///   return sum % 10 == 0
  /// }
  ///
  /// await forAll(luhnNumbers().mistyped()).check { card in #expect(!passesLuhn(card)) }
  /// ```
  public func mistyped() -> Identifiers {
    Identifiers(identifier: identifier, isMistyped: true)
  }

  /// A body, then its check; then, mistyped, a place and how far along to change it.
  public func draw(_ source: Source) -> String {
    let valid = identifier.withCheck(identifier.body(source))
    guard isMistyped else { return valid }
    return mistype(source, valid) { typed in identifier.valid(typed) }
  }
}

/// `valid` with the character at one place changed to another of its kind that `passes` refuses:
/// each other one in turn from the one drawn, as the check always catches one for a digit, and
/// nearly always the first for a letter. A try where no change fails `passes` is discarded, as a
/// filter discards one.
func mistype(_ source: Source, _ valid: String, passes: (String) -> Bool) -> String {
  var typed = Array(valid.utf8)
  let at = Int(source.choice(UInt64(typed.count - 1)))
  let alphabet = digits.contains(typed[at]) ? digits : letters
  let from = Int(typed[at] - alphabet[0])
  let step = 1 + Int(source.choice(UInt64(alphabet.count - 2)))
  for tried in 0..<alphabet.count - 1 {
    typed[at] = alphabet[(from + step + tried) % alphabet.count]
    let mistyped = ascii(typed)
    if !passes(mistyped) {
      return mistyped
    }
  }
  source.reject(by: "`.mistyped()`")
  return valid
}
