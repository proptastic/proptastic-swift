import Foundation

/// The line of the test an `XCTAssert…` failed on, shown above XCTest's own message (decision
/// 191): XCTest's says `XCTAssertEqual failed: ("1") is not equal to ("2")`, not what was
/// asserted, so the line says it.
///
/// ```text
/// ↳ XCTAssertEqual(sort(xs).count, xs.count)   SortXCTests.swift:22
/// XCTAssertEqual failed: ("1") is not equal to ("2")
/// ```
///
/// Swift Testing's `#expect` shows the expression and its values itself, so only XCTest's
/// failures get it. The statement starts at the assertion's `XCT` on its line, after a closure's
/// opening, or, for a helper's call on a line of its own, at the receiver it's chained on
/// (``Chained``); its lines are joined until its brackets close, without comments; one longer
/// than ``mostLines`` ends in `…`. Where the file can't be read there's no line, and the failure is
/// as before.
enum SourceLine {
  /// What a source line starts with, as Swift Testing marks what it adds under an issue.
  static let mark = "↳ "

  /// Between the statement and its place.
  static let gap = "   "

  /// The most lines a statement is read across.
  static let mostLines = 8

  /// The line at `line` of the file at `path`, cut to `width`, when the file can be read.
  static func at(path: String, line: Int, width: Int) -> String? {
    guard let source = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
    let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    guard let said = statement(lines, line) else { return nil }
    let name = (path as NSString).lastPathComponent
    return laidOut(Escaping.visible(said), place: "\(name):\(line)", width: width)
  }

  /// The statement at line `number` of `lines`, counted from 1, on one line; none on a blank.
  static func statement(_ lines: [String], _ number: Int) -> String? {
    guard number >= 1, number <= lines.count else { return nil }
    let (number, first) = firstPart(lines, number)
    var text = first.trimmingCharacters(in: .whitespaces)
    var next = number
    while next < lines.count, next - number + 1 < mostLines, continues(text, lines[next]) {
      join(&text, code(lines[next]).trimmingCharacters(in: .whitespaces))
      next += 1
    }
    let said = closed(text)
    guard !said.isEmpty else { return nil }
    return depth(said) > 0 ? said + " …" : said
  }

  /// Where the statement at line `number` of `lines` starts, and its first line's code from there:
  /// at the assertion's `XCT` on its line; for a call on a line of its own, chained on what's
  /// above, at the chain's receiver (``Chained``); else the line's code.
  private static func firstPart(_ lines: [String], _ number: Int) -> (Int, Substring) {
    let line = Substring(code(lines[number - 1]))
    if let assertion = line.range(of: "XCT") { return (number, line[assertion.lowerBound...]) }
    guard line.drop(while: \.isWhitespace).hasPrefix("."),
      let start = Chained(lines, number).start
    else { return (number, line) }
    return (start.line, Substring(code(lines[start.line - 1])).dropFirst(start.column))
  }

  /// Whether the statement in `text` goes on at `line`.
  private static func continues(_ text: String, _ line: String) -> Bool {
    let line = line.trimmingCharacters(in: .whitespaces)
    return depth(text) > 0 || line.hasPrefix(".")
  }

  /// `piece` after `text`, with a space between but where a bracket or a call meets.
  private static func join(_ text: inout String, _ piece: String) {
    guard let start = piece.first else { return }
    let tight = text.isEmpty || text.hasSuffix("(") || text.hasSuffix("[") || ").]".contains(start)
    text += (tight ? "" : " ") + piece
  }

  /// `text` without the brackets it closes that it didn't open, a closure's from the line it's
  /// on, and without a closing `;`.
  private static func closed(_ text: String) -> String {
    var said = text.trimmingCharacters(in: .whitespaces)
    while said.hasSuffix(";") || (depth(said) < 0 && said.last.map { ")]}".contains($0) } == true) {
      said = String(said.dropLast()).trimmingCharacters(in: .whitespaces)
    }
    return said
  }

  /// `line` without a `//` comment at its end.
  static func code(_ line: String) -> String {
    var scan = Scan(line)
    while let at = scan.next() {
      if line[at...].hasPrefix("//") { return String(line[..<at]) }
    }
    return line
  }

  /// The brackets `text` opens less those it closes, outside strings.
  static func depth(_ text: String) -> Int {
    var scan = Scan(text)
    var depth = 0
    while let at = scan.next() {
      switch text[at] {
      case "(", "[", "{": depth += 1
      case ")", "]", "}": depth -= 1
      default: break
      }
    }
    return depth
  }

  /// `↳ statement   place`, the statement cut with `…` where the whole would pass `width`, so the
  /// place always shows.
  static func laidOut(_ statement: String, place: String, width: Int) -> String {
    let room = max(1, width - mark.count - gap.count - place.count)
    let said = statement.count <= room ? statement : statement.prefix(room - 1) + "…"
    return mark + said + gap + place
  }

  /// A walk along a line, each character outside a string in turn: those are stepped over whole.
  private struct Scan {
    let text: String
    var at: String.Index

    init(_ text: String) {
      self.text = text
      at = text.startIndex
    }

    mutating func next() -> String.Index? {
      while at < text.endIndex, text[at] == "\"" { skipQuoted() }
      guard at < text.endIndex else { return nil }
      defer { at = text.index(after: at) }
      return at
    }

    private mutating func skipQuoted() {
      at = text.index(after: at)
      while at < text.endIndex, text[at] != "\"" {
        at =
          text.index(at, offsetBy: text[at] == "\\" ? 2 : 1, limitedBy: text.endIndex)
          ?? text.endIndex
      }
      if at < text.endIndex { at = text.index(after: at) }
    }
  }
}
