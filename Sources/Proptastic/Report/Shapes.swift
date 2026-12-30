import Foundation

/// The lines proptastic prints that `Colour` paints, each read by hand: a fact, a `!` warning
/// and a failure's header. A line of no shape here, such as the check's own message, is left as
/// it is.
enum Shapes {
  /// The facts' keys, a longer one before any it starts with.
  static let keys = [
    "shrunk counterexample", "counterexample", "fails for any", "pin it", "replay", "rerun",
  ]

  /// A fact under the header, `  shrunk counterexample: [0, 0]`: its indent of two spaces or more,
  /// its key, and what follows the colon.
  static func fact(_ line: String) -> FactLine? {
    let rest = line.drop { $0 == " " }
    guard line.distance(from: line.startIndex, to: rest.startIndex) >= 2 else { return nil }
    for key in keys where rest.hasPrefix(key + ":") {
      let indent = String(line[..<rest.startIndex])
      return FactLine(indent: indent, key: key, value: rest.dropFirst(key.count + 1))
    }
    return nil
  }

  /// A `!` warning, at the start of a line or two spaces in.
  static func isWarning(_ line: String) -> Bool {
    (line.hasPrefix("  ") ? line.dropFirst(2) : Substring(line)).hasPrefix("! ")
  }

  /// A failure's header painted, `sort() failed after 2 tries (seed 0x1b)`, or one that ends in
  /// its seed; or a pinned example's, `sort() failed on example 2 of 2`, or a replay token's, `sort()
  /// failed on the replayed input`, which have none: the name bold, `failed` red and the seed cyan.
  /// Nil for a line of no such shape.
  static func header(_ line: String) -> String? {
    guard let (name, rest) = named(line) else { return nil }
    let seed = seedEnding(rest)
    guard
      seed != nil || rest.hasPrefix("failed on example ") || rest == "failed on the replayed input"
    else { return nil }
    let middle = rest[..<(seed?.startIndex ?? rest.endIndex)]
    let after = rest[(seed?.endIndex ?? rest.endIndex)...]
    let painted = seed.map { Colour.code(Colour.cyan, $0) } ?? ""
    return Colour.code(Colour.bold, name) + " " + failed(middle) + painted + after
  }

  /// A random pass whose draws have no more ways to go than its tries, `few() passed 100 tries ·
  /// this draws 40 ways: .exhaustively() checks them all`, painted: the name bold, `passed`
  /// green, the hint dim but for the word that runs them all, cyan. Nil for a line of no such
  /// shape.
  static func exhaustible(_ line: String) -> String? {
    let word = ".exhaustively()"
    let end = "checks them all"
    guard let (name, rest) = named(line) else { return nil }
    guard rest.hasPrefix("passed "), rest.hasSuffix(" \(word) \(end)"),
      let dot = rest.range(of: " · ")
    else { return nil }
    let tries = rest[rest.index(rest.startIndex, offsetBy: "passed ".count)..<dot.lowerBound]
    let hint = rest[dot.upperBound...].dropLast(word.count + end.count + 2)
    guard hint.hasPrefix("this draws "), hint.hasSuffix(":") else { return nil }
    return Colour.code(Colour.bold, name) + " " + Colour.code(Colour.green, "passed")
      + " \(tries) · " + Colour.code(Colour.dim, hint) + " " + Colour.code(Colour.cyan, word) + " "
      + Colour.code(Colour.dim, end)
  }

  /// The test's name a line starts with, and what follows the space after it: its first word,
  /// and the display name after it where one is, `sort() ("sorting keeps size")`, its quotes
  /// read as a Swift string's, so a space or a quote escaped inside it doesn't end the name
  /// (decision 180). Nil for a line that starts with no name.
  static func named(_ line: String) -> (name: Substring, rest: Substring)? {
    guard let space = line.firstIndex(of: " "), space > line.startIndex else { return nil }
    let rest = line[line.index(after: space)...]
    guard rest.hasPrefix("(\""), let close = literalEnd(rest.dropFirst(2)),
      line[close...].hasPrefix("\") ")
    else { return (line[..<space], rest) }
    let end = line.index(close, offsetBy: 2)
    return (line[..<end], line[line.index(after: end)...])
  }

  /// Where the Swift string literal `text` starts inside ends: its closing quote, past each
  /// character a backslash escapes; nil where none does.
  private static func literalEnd(_ text: Substring) -> String.Index? {
    var escaping = false
    for index in text.indices {
      if escaping {
        escaping = false
      } else if text[index] == "\\" {
        escaping = true
      } else if text[index] == "\"" {
        return index
      }
    }
    return nil
  }

  /// `text` with the word `failed` it starts with red, where the word is whole.
  private static func failed(_ text: Substring) -> String {
    let after = text.dropFirst("failed".count)
    guard text.hasPrefix("failed"), after.hasPrefix(" ") || after.hasPrefix(":") else {
      return String(text)
    }
    return Colour.code(Colour.red, "failed") + after
  }

  /// The seed a line ends with, `0x5eed` in `… (seed 0x5eed)`, if it ends so.
  private static func seedEnding(_ line: Substring) -> Substring? {
    guard line.hasSuffix(")"), let open = line.range(of: " (seed 0x", options: .backwards)
    else { return nil }
    let seed = line[line.index(open.upperBound, offsetBy: -2)..<line.index(before: line.endIndex)]
    let digits = seed.dropFirst(2)
    return !digits.isEmpty && digits.allSatisfy { $0.isASCII && $0.isHexDigit } ? seed : nil
  }
}

/// A fact's line as `Shapes.fact` reads it: its indent, its key, and what follows the colon.
struct FactLine {
  var indent: String
  var key: String
  var value: Substring
}
