// A page's property that fails on purpose runs only where `PROPTASTIC_DOCS_FAILING=1`, so
// `swift test` passes. Its page's test runs it alone in a child process, the test binary started
// again as SwiftPM started this one, and holds what Swift Testing printed of its issue to
// `docs/output/<page>/<name>.txt`. It runs each again with `PROPTASTIC_COLOR=always`, as a terminal
// shows it, and holds that to `<name>.ansi` beside it, which the site shows in colour: with its
// escape codes taken out it must be the plain capture. Where a run prints no colour there's no
// `.ansi`.
import Foundation
import Testing

/// One property that fails on purpose, run for a page.
struct Failing {
  /// The capture's name: a page shows it as `<page>/<name>`.
  let name: String
  /// The test, by its id: `SortTests.SortTests/sortKeepsSize()`. Its suite is run, so a page's
  /// passing tests beside it run too, and only it may fail.
  let test: String
  /// The seed it runs with.
  let seed: String
  /// The variables it runs under, beyond the seed's.
  var under: [String: String] = [:]
}

/// Runs each of `failing` alone in a child process, and holds what Swift Testing printed of its
/// issue to `docs/output/<page>/<name>.txt`. A capture of the page's that no test here makes
/// fails, so one can't go stale.
func failures(_ page: String, _ failing: [Failing]) throws {
  var kept: Set<String> = []
  for property in failing {
    let plain = try issue(of: property, under: property.under, page: page)
    try Docs.hold(
      captured(page, property.name, "txt"), to: plain, named: "output/\(page)/\(property.name).txt")
    kept.insert("\(property.name).txt")
    guard property.under["PROPTASTIC_COLOR"] == nil else { continue }
    var coloured = property.under
    coloured["PROPTASTIC_COLOR"] = "always"
    let painted = try issue(of: property, under: coloured, page: page)
    #expect(stripped(painted) == plain, "\(page)/\(property.name) in colour isn't it plain")
    guard painted != plain else { continue }
    try Docs.hold(
      captured(page, property.name, "ansi"), to: painted,
      named: "output/\(page)/\(property.name).ansi")
    kept.insert("\(property.name).ansi")
  }
  try Docs.stale(page, kept: kept)
}

/// `docs/output/<page>/<name>.<kind>`.
private func captured(_ page: String, _ name: String, _ kind: String) -> URL {
  Docs.output.appending(path: page).appending(path: "\(name).\(kind)")
}

/// What Swift Testing printed of `property`'s one issue, run under `under`, masked as a reader's
/// run on any machine reads.
private func issue(of property: Failing, under: [String: String], page: String) throws -> String {
  let printed = try Child.run(property, under: under)
  let issues = printed.components(separatedBy: " recorded an issue at ").count - 1
  let block = Printed.issue(in: printed, of: property.test)
  guard issues == 1, let block else {
    Issue.record(
      "\(page)/\(property.name) didn't fail once alone, so a page can't show it:\n\(printed)")
    return ""
  }
  return Printed.masked(block)
}
