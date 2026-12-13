/// Groups and escapes, as `Regex` writes them.
extension PatternReader {
  /// The escapes refused, by their letter, each named as a refusal says it.
  static let refusedEscapes: [Unicode.Scalar: String] = [
    "b": "a boundary", "B": "a boundary", "y": "a boundary", "Y": "a boundary",
    "g": "a back reference", "k": "a back reference", "p": "a Unicode property",
    "P": "a Unicode property", "R": "a line break", "X": "a grapheme cluster",
  ]

  /// The escapes of one control character, by their letter.
  static let controls: [Unicode.Scalar: UInt32] = [
    "t": 0x9, "n": 0xA, "r": 0xD, "f": 0xC, "a": 0x7, "e": 0x1B, "b": 0x8,
  ]

  /// A group, its `(` read: its inside, which a capture, named or not, draws as it is. A
  /// lookaround, an atomic group, a back reference by name, flags and the groups `(*` starts are
  /// refused; a comment draws nothing.
  mutating func group(from start: Int) throws(Unreadable) -> PatternNode {
    if skip("*") {
      throw refused("a group proptastic can't draw", from: start)
    }
    if skip("?"), try groupKind(from: start) {
      return .sequence([])
    }
    let inside = try alternatives()
    at += 1
    return inside
  }

  /// What follows `(?`, read up to the group's inside; true for a comment, read to its end.
  mutating func groupKind(from start: Int) throws(Unreadable) -> Bool {
    let kind = next()
    switch kind {
    case ":": return false
    case "<", "P", "'":
      try name(from: start, opened: kind)
      return false
    case "=", "!": throw refused("a lookaround", from: start)
    case ">": throw refused("an atomic group", from: start)
    case "#":
      _ = text(upTo: ")")
      return true
    default:
      at -= 1
      _ = text(upTo: ")", or: ":")
      throw refused("a flag", from: start)
    }
  }

  /// A group's name, read past: `(?<name>`, `(?P<name>` or `(?'name'`; `(?P=name)` is a back
  /// reference. `Regex` refuses a lookbehind, `(?<=` and `(?<!`, itself.
  mutating func name(from start: Int, opened kind: Unicode.Scalar) throws(Unreadable) {
    if kind == "P", skip("=") {
      throw refused("a back reference", from: start)
    }
    at += kind == "P" ? 1 : 0
    _ = text(upTo: kind == "'" ? "'" : ">")
  }

  /// The scalars up to `close`, or to `or`, read past that one too; up to the end where there's
  /// neither.
  mutating func text(upTo close: Unicode.Scalar, or other: Unicode.Scalar? = nil) -> String {
    var text = String.UnicodeScalarView()
    while let next = peek(), next != close, next != other {
      text.append(self.next())
    }
    at = min(at + 1, scalars.count)
    return String(text)
  }

  /// An escape, its `\` read: a shorthand, an anchor at the start or the end, quoted text, or the
  /// characters it writes. A boundary, a back reference, a Unicode property and the escapes of
  /// more than one character are refused.
  mutating func escape(from start: Int) throws(Unreadable) -> PatternNode {
    let letter = next()
    if let set = Shorthands.set(letter) {
      return .characters(PatternClass(set.sure))
    }
    if let what = Self.refusedEscapes[letter] ?? ("1"..."9" ~= letter ? "a back reference" : nil) {
      throw refused(what, from: start)
    }
    switch letter {
    case "A", "G": return try anchored(start == 0, from: start)
    case "z", "Z": return try anchored(at == scalars.count, from: start)
    case "Q": return .sequence(quoted().map(PatternNode.literal))
    default: return .sequence(try points(letter, from: start).map(PatternNode.literal))
    }
  }

  /// The code points the escape `letter` writes, its letter read: a control, a code point in hex
  /// or octal, several in `\u{…}`, a named character, or the punctuation it escapes.
  mutating func points(_ letter: Unicode.Scalar, from start: Int) throws(Unreadable) -> [UInt32] {
    if let control = Self.controls[letter] {
      return [control]
    }
    switch letter {
    case "x": return peek() == "{" ? braced(16) : [digits(16, most: 2)]
    case "u": return peek() == "{" ? braced(16) : [digits(16, most: 4)]
    case "U": return [digits(16, most: 8)]
    case "o": return braced(8)
    case "0": return [digits(8, most: 3)]
    case "N": return [try named(from: start)]
    default: return [letter.value]
    }
  }

  /// The number up to `most` digits in `radix` write, 0 for none.
  mutating func digits(_ radix: UInt32, most: Int) -> UInt32 {
    var value: UInt32 = 0
    var count = 0
    while count < most, let next = peek(), let digit = UInt32(String(next), radix: Int(radix)) {
      value = value * radix + digit
      at += 1
      count += 1
    }
    return value
  }

  /// The numbers in `radix` inside braces, its `{` next, apart by white space.
  mutating func braced(_ radix: Int) -> [UInt32] {
    at += 1
    let inside = text(upTo: "}")
    return inside.split(whereSeparator: \.isWhitespace).compactMap { number in
      UInt32(number, radix: radix)
    }
  }

  /// The character `\N{…}` names, its `{` next: by its code point, `U+41`, or by its Unicode
  /// name, in any case and with `_` for a space. A name no character has is refused.
  mutating func named(from start: Int) throws(Unreadable) -> UInt32 {
    at += 1
    let name = text(upTo: "}")
    if name.hasPrefix("U+"), let point = UInt32(name.dropFirst(2), radix: 16) {
      return point
    }
    let key = name.uppercased().replacing("_", with: " ")
    let named = ScalarSet.of { scalar in scalar.properties.name == key }
    guard let range = named.ranges.first else { throw refused("a named character", from: start) }
    return range.lowerBound
  }

  /// The scalars quoted after `\Q`, up to `\E` or the end, read past.
  mutating func quoted() -> [UInt32] {
    var points: [UInt32] = []
    while let next = peek(), next != "\\" || peek(1) != "E" {
      points.append(self.next().value)
    }
    at = min(at + 2, scalars.count)
    return points
  }
}
