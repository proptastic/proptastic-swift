// A page's property that passes, where the page shows what a pass says: run alone in a child
// process, as a failing one is, and what proptastic printed as it passed held to
// `docs/output/<page>/<name>.txt`: its pass line, a followed model's lines with it, or a pass on
// threads, which says what it searched.
import Foundation
import Testing

/// Runs each of `passing` alone in a child process, and holds the lines proptastic printed as it
/// passed, in the order printed. A capture of the page's that no test here makes fails, so one can't go stale.
func passes(_ page: String, _ passing: [Failing]) throws {
  var kept: Set<String> = []
  for property in passing {
    let printed = try Child.run(property, under: property.under)
    let name = property.test.split(separator: "/").last.map(String.init) ?? property.test
    let said = proptastics(printed)
    let passed = said.contains { line in
      line.hasPrefix("\(name) passed") || line.hasPrefix("followed")
        || line.hasPrefix("passed on ")
    }
    guard passed else {
      Issue.record("\(page)/\(property.name) printed no pass, so a page can't show it:\n\(printed)")
      continue
    }
    let file = Docs.output.appending(path: page).appending(path: "\(property.name).txt")
    try Docs.hold(
      file, to: Printed.masked(said.joined(separator: "\n") + "\n"),
      named: "output/\(page)/\(property.name).txt")
    kept.insert("\(property.name).txt")
  }
  try Docs.stale(page, kept: kept)
}

/// The lines of `printed` that proptastic wrote, once Swift Testing's run started: each but the
/// framework's own, which start with its symbols.
func proptastics(_ printed: String) -> [String] {
  let lines = printed.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
  let started = lines.firstIndex { line in line.hasPrefix("\u{25c7} Test run started.") } ?? 0
  let frameworks: [Character] = ["\u{25c7}", "\u{2714}", "\u{2718}", "\u{21b3}"]
  return lines[started...].filter { line in
    !line.isEmpty && !frameworks.contains { symbol in line.first == symbol }
  }
}
