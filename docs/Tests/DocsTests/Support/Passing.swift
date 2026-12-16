// A page's property that passes, where the page shows what a pass says: run alone in a child
// process, as a failing one is, and the line proptastic printed as it passed held to
// `docs/output/<page>/<name>.txt`.
import Foundation
import Testing

/// Runs each of `passing` alone in a child process, and holds the line proptastic printed as it
/// passed. A capture of the page's that no test here makes fails, so one can't go stale.
func passes(_ page: String, _ passing: [Failing]) throws {
  var kept: Set<String> = []
  for property in passing {
    let printed = try Child.run(property, under: property.under)
    let name = property.test.split(separator: "/").last.map(String.init) ?? property.test
    let said = printed.split(separator: "\n").first { line in line.hasPrefix("\(name) passed") }
    guard let said else {
      Issue.record("\(page)/\(property.name) printed no pass, so a page can't show it:\n\(printed)")
      continue
    }
    let file = Docs.output.appending(path: page).appending(path: "\(property.name).txt")
    try Docs.hold(
      file, to: Printed.masked(String(said) + "\n"), named: "output/\(page)/\(property.name).txt")
    kept.insert("\(property.name).txt")
  }
  try Docs.stale(page, kept: kept)
}
