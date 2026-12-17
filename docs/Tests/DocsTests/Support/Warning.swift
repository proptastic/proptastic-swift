// A page's property that passes with a warning on stderr: run alone in a child process, as a
// failing one is, and what proptastic warned of held to `docs/output/<page>/<name>.txt`. How long
// a `slow` warning says drawing took differs from run to run, so where only that differs, the
// capture keeps the figure of the run that wrote it.
import Foundation
import Testing

/// Runs each of `passing` alone in a child process, and holds the lines proptastic printed as it
/// passed, its warnings, but for the seconds a `slow` one took. A capture of the page's that no
/// test here makes fails, so one can't go stale.
func warns(_ page: String, _ passing: [Failing]) throws {
  var kept: Set<String> = []
  for property in passing {
    let printed = try Child.run(property, under: property.under)
    let name = property.test.split(separator: "/").last.map(String.init) ?? property.test
    let said = proptastics(printed)
    guard printed.contains("\u{2714} Test \(name) passed"), !said.isEmpty else {
      Issue.record("\(page)/\(property.name) didn't pass with a warning:\n\(printed)")
      continue
    }
    let file = Docs.output.appending(path: page).appending(path: "\(property.name).txt")
    let now = Printed.masked(said.joined(separator: "\n") + "\n")
    let named = "output/\(page)/\(property.name).txt"
    try Docs.hold(file, to: Seconds.kept(Docs.read(file), now), named: named)
    kept.insert("\(property.name).txt")
  }
  try Docs.stale(page, kept: kept)
}

/// How long a `slow` warning says drawing took, which no two runs agree on.
enum Seconds {
  /// What comes before and after the figure.
  static let around = (" values took ", " s, not counting the checks")

  /// `kept` where it differs from `now` only in the seconds a `slow` warning took, so a page keeps
  /// the figure of the run that wrote it; else `now`.
  static func kept(_ kept: String, _ now: String) -> String {
    masked(kept) == masked(now) ? kept : now
  }

  /// `text` with each figure of seconds a `slow` warning gives shown as `…`.
  static func masked(_ text: String) -> String {
    let (before, after) = around
    var out = ""
    var rest = Substring(text)
    while let found = rest.range(of: before) {
      out += rest[..<found.upperBound]
      rest = rest[found.upperBound...]
      let figure = rest.prefix { character in character.isNumber || ",.".contains(character) }
      if !figure.isEmpty, rest.dropFirst(figure.count).hasPrefix(after) {
        out += "…"
        rest = rest.dropFirst(figure.count)
      }
    }
    return out + rest
  }
}
