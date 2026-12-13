/// Which characters proptastic escapes in a value, a pin line or an event, so a drawn string can't
/// hide or reorder what a person or an agent reads (decisions 17 and 101): controls, format
/// characters (U+202E among them), surrogates, private use, unassigned code points, and the line
/// and paragraph separators, as Unicode 16.0.0 assigns them (the contract's `escaping`). The
/// version is the contract's, never the toolchain's: `Unicode.Scalar.Properties` moves with
/// Swift's Unicode, so a character assigned since would print as an escape on one toolchain and as
/// itself on another.
enum Escaping {
  /// Whether `scalar` is escaped, as `escapedRanges` says.
  static func escaped(_ scalar: Unicode.Scalar) -> Bool {
    held(scalar.value)
  }

  /// Whether one of `escapedRanges` holds `point`: they're ascending and apart, so a search by
  /// halves finds the one that could.
  static func held(_ point: UInt32) -> Bool {
    var low = 0
    var high = escapedRanges.count
    while low < high {
      let middle = (low + high) / 2
      let range = escapedRanges[middle]
      if range.last < point {
        low = middle + 1
      } else if range.first > point {
        high = middle
      } else {
        return true
      }
    }
    return false
  }

  /// `text` as a Swift string literal, `"right-to-left \u{202e} mark"`: quotes, backslashes, line
  /// feeds, tabs and returns by their short escapes, and each character a reader can't see as
  /// `\u{…}` (E7), never as `debugDescription` would.
  static func quoted(_ text: some StringProtocol) -> String {
    "\"" + text.unicodeScalars.map(literal).joined() + "\""
  }

  /// `text` as it is, but for each character a reader can't see, written `\u{…}`: a value's text
  /// that isn't a string literal, such as a type's own `description`.
  static func visible(_ text: String) -> String {
    text.unicodeScalars.map { scalar in escaped(scalar) ? unicode(scalar) : String(scalar) }
      .joined()
  }

  /// `scalar` as it reads inside a Swift string literal.
  private static func literal(_ scalar: Unicode.Scalar) -> String {
    switch scalar {
    case "\"": "\\\""
    case "\\": "\\\\"
    case "\n": "\\n"
    case "\t": "\\t"
    case "\r": "\\r"
    case _ where escaped(scalar): unicode(scalar)
    default: String(scalar)
    }
  }

  /// `scalar` as Swift's escape for any code point, `\u{202e}`.
  private static func unicode(_ scalar: Unicode.Scalar) -> String {
    "\\u{" + String(scalar.value, radix: 16) + "}"
  }
}
