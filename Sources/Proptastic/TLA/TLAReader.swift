/// Why TLC's text isn't a value proptastic can read, or a value isn't one TLA+ has.
struct NotTLA: Error, Equatable {
  let reason: String
}

extension TLA {
  /// A value read from TLC's text: `<<"Reserve", A>>`, `(A :> "new" @@ B :> "new")`, `[a |-> 1]`,
  /// `{1, 2}`, `"text"`, `TRUE`, `-3`, or a model value's name.
  static func read(_ text: String) throws(NotTLA) -> TLA {
    let reader = TLAReader(text)
    let value = try reader.value()
    reader.space()
    guard reader.atEnd else { throw reader.wrong("the end") }
    return value
  }
}

/// TLC's text, read a character at a time from `at`.
private final class TLAReader {
  let text: String
  let scalars: [Unicode.Scalar]
  var at = 0

  init(_ text: String) {
    self.text = text
    scalars = Array(text.unicodeScalars)
  }

  var atEnd: Bool { at == scalars.count }

  /// The character at `at`, none at the end.
  var current: Unicode.Scalar? { at < scalars.count ? scalars[at] : nil }

  /// The value from here.
  func value() throws(NotTLA) -> TLA {
    if take("<<") { return .seq(try items(">>")) }
    switch current {
    case "{":
      at += 1
      return .set(try items("}"))
    case "(": return try function()
    case "[": return try record()
    case "\"": return try string()
    default: return try word()
    }
  }

  /// The values up to `close`, separated by commas.
  private func items(_ close: String) throws(NotTLA) -> [TLA] {
    if take(close) { return [] }
    var out: [TLA] = []
    repeat { out.append(try value()) } while take(",")
    try expect(close)
    return out
  }

  /// `(a :> 1 @@ b :> 2)`, or a value in brackets.
  private func function() throws(NotTLA) -> TLA {
    at += 1
    var out: [TLA.Entry] = []
    repeat {
      let key = try value()
      guard take(":>") else {
        try expect(")")
        return key
      }
      out.append(TLA.Entry(key.plainly, try value()))
    } while take("@@")
    try expect(")")
    return .sorted(out)
  }

  /// `[a |-> 1, b |-> 2]`.
  private func record() throws(NotTLA) -> TLA {
    at += 1
    if take("]") { return .map([]) }
    var out: [TLA.Entry] = []
    repeat {
      space()
      let field = try name()
      try expect("|->")
      out.append(TLA.Entry(field, try value()))
    } while take(",")
    try expect("]")
    return .sorted(out)
  }

  /// `"text"`, a backslash escaping the character after it.
  private func string() throws(NotTLA) -> TLA {
    at += 1
    var out = String.UnicodeScalarView()
    while let scalar = current {
      at += 1
      switch scalar {
      case "\"": return .text(String(out))
      case "\\":
        if let escaped = current { out.append(escaped) }
        at += 1
      default: out.append(scalar)
      }
    }
    at = scalars.count
    throw wrong("'\"'")
  }

  /// A number, `TRUE`, `FALSE`, or a model value's name.
  private func word() throws(NotTLA) -> TLA {
    let word = try name()
    if TLA.whole(word) { return .number(word) }
    switch word {
    case "TRUE": return .bool(true)
    case "FALSE": return .bool(false)
    default: return .text(word)
    }
  }

  /// The letters, digits, `_` and `-` from here: a word, or what's wrong when there are none.
  private func name() throws(NotTLA) -> String {
    let start = at
    while let scalar = current, TLA.inWord(scalar) || scalar == "-" { at += 1 }
    guard at > start else { throw wrong("a value") }
    return String(String.UnicodeScalarView(scalars[start..<at]))
  }

  /// Reads past any space.
  func space() {
    while let scalar = current, scalar.properties.isWhitespace { at += 1 }
  }

  /// Whether `token` comes next, after any space: if it does, it's read.
  private func take(_ token: String) -> Bool {
    space()
    let wanted = Array(token.unicodeScalars)
    guard scalars[at...].starts(with: wanted) else { return false }
    at += wanted.count
    return true
  }

  private func expect(_ token: String) throws(NotTLA) {
    guard take(token) else { throw wrong("'\(token)'") }
  }

  /// What's wrong, where: the place counted in bytes of UTF-8, as every edition counts it.
  func wrong(_ expected: String) -> NotTLA {
    let place = String(String.UnicodeScalarView(scalars[..<at])).utf8.count
    return NotTLA(reason: "not a TLA+ value: expected \(expected) at \(place) of \(text)")
  }
}

extension TLA {
  /// Whether `text` is a whole number: digits, perhaps after a `-`.
  static func whole(_ text: String) -> Bool {
    let digits = text.hasPrefix("-") ? text.dropFirst() : Substring(text)
    return !digits.isEmpty && digits.allSatisfy(\.isASCIIDigit)
  }

  /// Whether `scalar` is a letter, a digit or `_`, as a TLA+ name's characters are.
  static func inWord(_ scalar: Unicode.Scalar) -> Bool {
    scalar.properties.isAlphabetic || scalar.properties.numericType != nil || scalar == "_"
  }
}
