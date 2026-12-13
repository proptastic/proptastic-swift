/// Named alphabets for `strings().from(…)`, every one ASCII, each in the order `strings()` ranks
/// characters, so a counterexample shrinks to the same character either way:
/// `strings().from(.letters, .digits)` (decision 96, E27). They're `String`'s static members, so
/// they read after a dot where an alphabet goes.
///
/// They're text, not types: give several and their characters follow one another, a character in
/// two drawn twice as often. Formats such as an email or a host name aren't alphabets.
extension String {
  /// The ten digits.
  public static let digits = "0123456789"

  /// The digits, then the hex letters, lower case first.
  public static let hexDigits = "0123456789abcdefABCDEF"

  /// The lower-case letters.
  public static let lowercase = "abcdefghijklmnopqrstuvwxyz"

  /// The upper-case letters.
  public static let uppercase = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

  /// The letters, lower case first.
  public static let letters = lowercase + uppercase

  /// The letters, lower case first, then the digits.
  public static let alphanumeric = letters + digits

  /// Printable ASCII in strings' own order: the letters, the digits, the space, then punctuation.
  public static let printableASCII = alphanumeric + " !\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~"

  /// ASCII's whitespace, the space first: the space, tab, line feed, carriage return, vertical
  /// tab and form feed.
  public static let whitespace = " \t\n\r\u{b}\u{c}"
}
