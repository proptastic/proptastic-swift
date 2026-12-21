/// Where a call on a line of its own, `.located()`, starts once the calls it's chained on are put
/// before it (decision 191). A failure in a helper method names the line the method's call is on,
/// as `#line` says it, so `.located()` on the last of a chain's lines starts at its receiver, `fee`,
/// on the line the chain begins: `fee.map { … }.located()`, not `.located()` alone.
///
/// It reads back over names, `?`, `!`, bracketed groups and trailing closures, across lines that
/// start with a `.`, as far as ``SourceLine/mostLines`` lines. A line that doesn't start with a
/// `.` chains on nothing, nor does one with nothing before it to chain on.
struct Chained {
  /// One character of the lines read back, outside comments: the line it's on, counted from 1,
  /// and its place in that line's code.
  private struct Placed {
    let character: Character
    let line: Int
    let column: Int
  }

  /// The lines read back, the last cut after the call's `.`.
  private let text: [Placed]

  /// The lines up to `number` of `lines`, counted from 1, as far back as the most lines.
  init(_ lines: [String], _ number: Int) {
    let top = max(1, number - SourceLine.mostLines)
    var text: [Placed] = []
    for line in top...number {
      var characters = Array(SourceLine.code(lines[line - 1]))
      if line == number {
        let indent = characters.prefix { character in character.isWhitespace }.count
        characters = Array(characters.prefix(indent + 1))
      }
      text += characters.enumerated().map { column, character in
        Placed(character: character, line: line, column: column)
      }
      text.append(Placed(character: "\n", line: line, column: characters.count))
    }
    self.text = text.dropLast()
  }

  /// The line, counted from 1, and the place in its code where the chain starts; nil where the
  /// call isn't chained on anything.
  var start: (line: Int, column: Int)? {
    var start = text.count
    while true {
      let before = beforeSpace(start)
      guard before > 0, text[before - 1].character == "." else { break }
      let end = beforeSpace(before - 1)
      let receiver = receiverStart(end)
      guard receiver < end else { break }
      start = receiver
    }
    guard start < text.count else { return nil }
    return (text[start].line, text[start].column)
  }

  /// The place before the white space that ends at `end`.
  private func beforeSpace(_ end: Int) -> Int {
    var at = end
    while at > 0, text[at - 1].character.isWhitespace { at -= 1 }
    return at
  }

  /// Where the receiver that ends at `end` starts: its names, `?`, `!`, bracketed groups and
  /// trailing closures, read back to what can't be part of it.
  private func receiverStart(_ end: Int) -> Int {
    var at = end
    while at > 0 {
      let character = text[at - 1].character
      if Self.named(character) {
        at -= 1
      } else if let open = Self.opening[character], let opened = opening(at - 1, open) {
        at = open == "{" ? trailing(opened) : opened
      } else {
        return at
      }
    }
    return at
  }

  /// Whether `character` can be part of a name, or follow one: `words!`, `first?`, `$0`.
  private static func named(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || "_$?!".contains(character)
  }

  /// Where a closure that opens at `opened` starts as part of a receiver: at the call it trails,
  /// a space before it, `filter { … }`, where there's one; else at its brace.
  private func trailing(_ opened: Int) -> Int {
    let before = beforeSpace(opened)
    guard before > 0,
      Self.named(text[before - 1].character) || ")]".contains(text[before - 1].character)
    else { return opened }
    return before
  }

  /// The bracket each closing one closes, a generic's `>` among them: `Set<Int>()`.
  private static let opening: [Character: Character] = [")": "(", "]": "[", "}": "{", ">": "<"]

  /// Where the bracket `open` is that the closing one at `at` closes; nil if it isn't there.
  private func opening(_ at: Int, _ open: Character) -> Int? {
    let close = text[at].character
    var depth = 0
    for place in stride(from: at, through: 0, by: -1) {
      let character = text[place].character
      if character == close {
        depth += 1
      } else if character == open {
        depth -= 1
        if depth == 0 { return place }
      }
    }
    return nil
  }
}
