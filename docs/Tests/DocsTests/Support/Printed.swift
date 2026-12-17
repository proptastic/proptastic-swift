// What a page shows of a run: one test's issue as Swift Testing prints it, and the parts that
// differ from machine to machine masked, as the Rust edition's docs mask them.
import Foundation

enum Printed {
  /// The lines Swift Testing printed of `test`'s issue in `printed`: from its `recorded an issue
  /// at` line to the next line of Swift Testing's own, which starts with its symbol and names a
  /// test or a suite. A test with a display name, `@Test("…")`, is named by it, quoted, as
  /// `shownAs`. None where it recorded none.
  static func issue(in printed: String, of test: String, shownAs: String? = nil) -> String? {
    let name =
      shownAs.map { shown in "\"\(shown)\"" }
      ?? String(test[test.index(after: test.lastIndex(of: "/") ?? test.startIndex)...])
    let lines = printed.split(separator: "\n", omittingEmptySubsequences: false)
    guard
      let start = lines.firstIndex(where: { $0.contains(" Test \(name) recorded an issue at ") })
    else { return nil }
    let rest = lines[(start + 1)...]
    let end = rest.firstIndex(where: isSwiftTestings) ?? lines.endIndex
    return lines[start..<end].joined(separator: "\n") + "\n"
  }

  /// The lines XCTest printed of `test`'s failure in `printed`: from its `error:` line, which
  /// names the method, to the next of XCTest's own, `Test Case '…' failed`. None where it recorded
  /// none.
  static func failure(in printed: String, of test: String) -> String? {
    let method = String(test[test.index(after: test.lastIndex(of: "/") ?? test.startIndex)...])
    let lines = printed.split(separator: "\n", omittingEmptySubsequences: false)
    guard let start = lines.firstIndex(where: { $0.contains(": error: ") && $0.contains(method) })
    else { return nil }
    let rest = lines[(start + 1)...]
    let end = rest.firstIndex { $0.hasPrefix("Test Case '") } ?? lines.endIndex
    return lines[start..<end].joined(separator: "\n") + "\n"
  }

  /// Whether `line` is one of Swift Testing's own: a symbol, then `Test` or `Suite`.
  static func isSwiftTestings(_ line: Substring) -> Bool {
    let words = line.split(separator: " ", maxSplits: 2)
    return words.count > 1 && !line.hasPrefix(" ") && ["Test", "Suite"].contains(words[1])
  }

  /// `text` as it reads on any machine: the package's folder taken off its paths, and the agent
  /// format's fence token, random each run, shown as `0badc0de`, as the other editions' docs show
  /// it.
  static func masked(_ text: String) -> String {
    fenced(text.replacingOccurrences(of: Docs.root.path + "/", with: ""))
  }

  /// `text` with each `proptastic-data` fence's token, eight hex digits, shown as `0badc0de`.
  static func fenced(_ text: String) -> String {
    let marker = "proptastic-data "
    var out = ""
    var rest = Substring(text)
    while let found = rest.range(of: marker) {
      out += rest[..<found.upperBound]
      rest = rest[found.upperBound...]
      let token = rest.prefix(8)
      if token.count == 8, token.allSatisfy(\.isHexDigit), rest.dropFirst(8).hasPrefix(">>") {
        out += "0badc0de"
        rest = rest.dropFirst(8)
      }
    }
    return out + rest
  }
}

/// `text` with its colour taken out, every SGR escape (`ESC [ … m`), as a reader without colour
/// sees it.
func stripped(_ text: String) -> String {
  var out = ""
  var rest = Substring(text)
  while let found = rest.range(of: "\u{1b}[") {
    out += rest[..<found.lowerBound]
    let after = rest[found.upperBound...]
    let codes = after.prefix { $0.isASCII && ($0.isNumber || $0 == ";") }
    if after.dropFirst(codes.count).hasPrefix("m") {
      rest = after.dropFirst(codes.count + 1)
    } else {
      out += rest[found]
      rest = after
    }
  }
  return out + rest
}
