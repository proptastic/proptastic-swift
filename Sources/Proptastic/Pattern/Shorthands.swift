/// What a class holds as `Regex` reads it a scalar at a time: the scalars it matches wherever they
/// stand, and those it matches only in some places. `Regex` matches an ASCII digit or `_` with
/// `\w` only before a scalar below U+0300 or at the end, so a class they're in or out of by `\w` or
/// `\W` is unsure of them; it draws only the scalars it's sure of, so no draw stands one where
/// `Regex` wouldn't match it.
struct Members: Equatable {
  /// The scalars it matches wherever they stand.
  let sure: ScalarSet
  /// The scalars it matches only in some places, which it never draws.
  let unsure: ScalarSet

  /// `sure`, and `unsure`, none by default.
  init(_ sure: ScalarSet, unsure: ScalarSet = ScalarSet([])) {
    self.sure = sure
    self.unsure = unsure
  }

  /// The members of either.
  func union(_ other: Members) -> Members {
    Members(sure.union(other.sure), unsure: unsure.union(other.unsure))
  }

  /// Every scalar it doesn't hold, unsure of the same ones.
  var inverted: Members {
    Members(sure.union(unsure).inverted, unsure: unsure)
  }
}

/// The shorthand classes, `\d \w \s \h \v` and their capitals, as Swift's `Regex` reads them a
/// Unicode scalar at a time: `\d` any scalar with a numeric type, `\w` the alphabetic scalars,
/// unsure of the ASCII digits and `_`, `\s` Unicode's White_Space, `\v` the seven line ends, and
/// `\h` the white space that isn't one. `.` is every scalar but the line ends, as `\V` is.
enum Shorthands {
  /// `\v`: line feed, the vertical tab, form feed, carriage return, next line, and the line and
  /// paragraph separators.
  static let vertical = ScalarSet([0xA...0xD, 0x85...0x85, 0x2028...0x2029])

  /// `\d`.
  static let digit = ScalarSet.of { scalar in scalar.properties.numericType != nil }

  /// `\w`: the alphabetic scalars, unsure of the ASCII digits and `_`.
  static let word = Members(
    ScalarSet.of { scalar in scalar.properties.isAlphabetic },
    unsure: ScalarSet([0x30...0x39, 0x5F...0x5F]))

  /// `\s`.
  static let space = ScalarSet.of { scalar in scalar.properties.isWhitespace }

  /// `\h`.
  static let horizontal = ScalarSet.of { scalar in
    scalar.properties.isWhitespace && !vertical.holds(scalar.value)
  }

  /// Each shorthand by its letter.
  private static let byLetter: [Unicode.Scalar: @Sendable () -> Members] = [
    "d": { Members(digit) }, "D": { Members(digit).inverted }, "w": { word },
    "W": { word.inverted }, "s": { Members(space) }, "S": { Members(space).inverted },
    "h": { Members(horizontal) }, "H": { Members(horizontal).inverted },
    "v": { Members(vertical) }, "V": { Members(vertical).inverted },
  ]

  /// The class the shorthand `letter` writes, nil when it writes none.
  static func set(_ letter: Unicode.Scalar) -> Members? {
    byLetter[letter]?()
  }
}
