/// Why a pattern can't be drawn from: the message `matching()` is refused with.
struct Unreadable: Error, Equatable {
  /// The refusal, as the property says it.
  let message: String
}

/// Reads a regular expression in Swift's `Regex` syntax into what `matching()` draws from, for
/// the parts that draw a character (decision 42): literals and escapes, `.`, classes with ranges,
/// negation and classes inside them, the shorthands `\d \w \s \h \v` and their capitals, groups
/// (plain, non-capturing and named), alternation, and the quantifiers `* + ? {n} {n,} {n,m} {,m}`,
/// lazy or possessive alike; `^` at the start and `$` at the end. A part that limits a match
/// without drawing a character is refused, naming it, rather than drawn wrong. It reads only an
/// expression `Regex` compiled, so what `Regex` refuses never reaches it.
struct PatternReader {
  /// The expression, as written.
  let pattern: String
  /// Its Unicode scalars, which a refusal counts its place in.
  let scalars: [Unicode.Scalar]
  /// The place of the next scalar to read.
  var at = 0

  /// `pattern` read, or refused.
  static func read(_ pattern: String) throws(Unreadable) -> PatternNode {
    var reader = PatternReader(pattern: pattern, scalars: Array(pattern.unicodeScalars))
    return try reader.alternatives()
  }

  /// The scalar `ahead` past the next, nil past the end.
  func peek(_ ahead: Int = 0) -> Unicode.Scalar? {
    at + ahead < scalars.count ? scalars[at + ahead] : nil
  }

  /// Whether the next scalar is `scalar`, read past it if so.
  mutating func skip(_ scalar: Unicode.Scalar) -> Bool {
    guard peek() == scalar else { return false }
    at += 1
    return true
  }

  /// The next scalar, read.
  mutating func next() -> Unicode.Scalar {
    at += 1
    return scalars[at - 1]
  }

  /// The refusal of `what`, written from `start` to here.
  func refused(_ what: String, from start: Int) -> Unreadable {
    var part = String.UnicodeScalarView()
    part.append(contentsOf: scalars[start..<at])
    return Unreadable(
      message:
        "proptastic: matching() can't draw \(what), \(String(part)), at \(start) in \(pattern)"
    )
  }

  /// The alternatives up to the end or the group's `)`; one alone is itself.
  mutating func alternatives() throws(Unreadable) -> PatternNode {
    var branches = [try sequence()]
    while skip("|") {
      branches.append(try sequence())
    }
    return branches.count == 1 ? branches[0] : .either(branches)
  }

  /// The parts up to the end, a `|` or a `)`.
  mutating func sequence() throws(Unreadable) -> PatternNode {
    var parts: [PatternNode] = []
    while let next = peek(), next != "|", next != ")" {
      parts.append(try piece())
    }
    return .sequence(parts)
  }

  /// A part and its quantifier, if it has one.
  mutating func piece() throws(Unreadable) -> PatternNode {
    let part = try atom()
    guard let times = quantifier() else { return part }
    return .repeated(part, times)
  }

  /// One part: a group, a class, `.`, an anchor, an escape or a literal.
  mutating func atom() throws(Unreadable) -> PatternNode {
    let start = at
    let scalar = next()
    switch scalar {
    case "(": return try group(from: start)
    case "[": return try topClass(from: start)
    case ".": return .characters(PatternClass(Shorthands.vertical.inverted))
    case "^": return try anchored(start == 0, from: start)
    case "$": return try anchored(at == scalars.count, from: start)
    case "\\": return try escape(from: start)
    default: return .literal(scalar.value)
    }
  }

  /// An anchor, which draws nothing, as the whole match is anchored anyway, where it `fits`: at
  /// the start or the end. Anywhere else it's refused.
  func anchored(_ fits: Bool, from start: Int) throws(Unreadable) -> PatternNode {
    guard fits else { throw refused("an anchor inside the expression", from: start) }
    return .sequence([])
  }

  /// A quantifier, `*`, `+`, `?` or one in braces, and the `?` or `+` that makes it lazy or
  /// possessive, which draw alike; nil where there's none.
  mutating func quantifier() -> Repeat? {
    guard let times = symbol() ?? braces() else { return nil }
    _ = skip("?") || skip("+")
    return times
  }

  /// `*`, `+` or `?`.
  mutating func symbol() -> Repeat? {
    let times: Repeat? =
      switch peek() {
      case "*": Repeat(least: 0, most: nil)
      case "+": Repeat(least: 1, most: nil)
      case "?": Repeat(least: 0, most: 1)
      default: nil
      }
    at += times == nil ? 0 : 1
    return times
  }

  /// `{n}`, `{n,}`, `{n,m}` or `{,m}`, spaces allowed around each number, as `Regex` reads them;
  /// nil where the braces are none of these, which are then literal.
  mutating func braces() -> Repeat? {
    var reading = self
    guard reading.skip("{") else { return nil }
    let least = reading.number()
    let most = reading.skip(",") ? reading.number() : least
    guard reading.skip("}"), least != nil || most != nil else { return nil }
    self = reading
    return Repeat(least: least ?? 0, most: most)
  }

  /// A whole number in decimal digits, with any white space around it; nil where there are none.
  mutating func number() -> Int? {
    skipSpaces()
    var digits = ""
    while let next = peek(), ("0"..."9").contains(next) {
      digits.unicodeScalars.append(self.next())
    }
    skipSpaces()
    return Int(digits)
  }

  /// Reads past any white space.
  mutating func skipSpaces() {
    while let next = peek(), next.properties.isWhitespace {
      at += 1
    }
  }
}
