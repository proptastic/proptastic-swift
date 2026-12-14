/// A token of a TLA+ expression, where it is in the source, and whether it's the first on its line:
/// TLA+ reads a bulleted `\/` list by its columns.
struct Token: Equatable {
  let text: String
  /// Where it starts and ends, in the source's characters.
  let start: Int
  let end: Int
  let line: Int
  let column: Int
  let first: Bool

  func `is`(_ text: String) -> Bool { self.text == text }

  /// Whether it's a name: it starts with a letter or `_`.
  var identifier: Bool {
    text.first.map { first in (first.isASCII && first.isLetter) || first == "_" } ?? false
  }
}

/// TLA+ source as tokens, comments blanked out first so every column stays where it was.
enum Tokens {
  /// The operators of more than one character a token can be, longest first.
  static let operators = ["\\/", "/\\", "<<", ">>", "=="]

  /// The source with each comment's characters, all but its line breaks, turned to spaces: each
  /// `(* … *)`, then each `\* …` to the end of its line.
  static func uncommented(_ source: String) -> String {
    var out = Array(source)
    var at = 0
    while at + 1 < out.count {
      if let end = commentEnd(out, at) {
        for place in at..<end where out[place] != "\n" { out[place] = " " }
      }
      at += 1
    }
    return String(out)
  }

  /// Where the comment starting at `at` ends, if one does: after its `*)`, or at its line's end.
  private static func commentEnd(_ text: [Character], _ at: Int) -> Int? {
    switch (text[at], text[at + 1]) {
    case ("(", "*"):
      let closes = stride(from: at + 2, to: text.count - 1, by: 1).first { close in
        text[close] == "*" && text[close + 1] == ")"
      }
      return closes.map { close in close + 2 }
    case ("\\", "*"): return text[at...].firstIndex(of: "\n") ?? text.count
    default: return nil
    }
  }

  /// Every token of `source`, which has no comments.
  static func of(_ source: String) -> [Token] {
    let characters = Array(source)
    var tokens: [Token] = []
    var line = 1
    var lineStart = 0
    var lastLine = 0
    var at = 0
    while at < characters.count {
      let character = characters[at]
      if character == "\n" {
        line += 1
        lineStart = at + 1
      }
      if character.isWhitespace {
        at += 1
        continue
      }
      let length = Self.length(characters[at...])
      tokens.append(
        Token(
          text: String(characters[at..<at + length]), start: at, end: at + length, line: line,
          column: at - lineStart, first: line != lastLine))
      lastLine = line
      at += length
    }
    return tokens
  }

  /// How long the token at the start of `rest` is: an operator, a `\` word, a name, digits, a
  /// string, or one character.
  static func length(_ rest: ArraySlice<Character>) -> Int {
    if let found = operators.first(where: { op in rest.starts(with: op) }) { return found.count }
    let first = rest[rest.startIndex]
    let word = { (from: Int, inside: (Character) -> Bool) in
      (rest.dropFirst(from).firstIndex { character in !inside(character) } ?? rest.endIndex)
        - rest.startIndex
    }
    if first == "\\" { return word(1) { character in character.isASCII && character.isLetter } }
    if (first.isASCII && first.isLetter) || first == "_" {
      return word(0) { character in
        character.isASCII && (character.isLetter || character.isNumber) || character == "_"
      }
    }
    if first.isASCII, first.isNumber {
      return word(0) { character in character.isASCII && character.isNumber }
    }
    if first == "\"", let close = closing(rest.dropFirst()) { return close - rest.startIndex + 1 }
    return 1
  }

  /// Where the string whose text starts `rest` closes: its first quote no backslash escapes.
  private static func closing(_ rest: ArraySlice<Character>) -> Int? {
    var escaped = false
    for place in rest.indices {
      if rest[place] == "\"", !escaped { return place }
      escaped = rest[place] == "\\" && !escaped
    }
    return nil
  }
}
