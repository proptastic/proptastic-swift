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
  /// The test, by its id: `SortTests.SortTests/sortKeepsSize()`, or an XCTest method's,
  /// `SortTests.SortXCTests/testSortKeepsSize`. It runs alone, its suite's traits applied.
  let test: String
  /// The seed it runs with.
  let seed: String
  /// The variables it runs under, beyond the seed's.
  var under: [String: String] = [:]
  /// The name Swift Testing shows it by, `@Test("…")`'s, where it has one.
  var shownAs: String?
  /// The framework that runs it.
  var framework: Framework = .swiftTesting
  /// The one system it's captured on, where what's printed around proptastic's report is the
  /// framework's own and differs between them, as XCTest's does: none where it's the same on both.
  /// On the other, its capture is kept as that system wrote it.
  var only: Platform?
  /// Whether it's captured on Swift 6.3 and older alone, where Swift's own words in it differ on
  /// 6.4: the line in the standard library a trap names, or a value Swift Testing no longer keeps.
  var olderSwift = false
  /// The version of the tz database it's captured under, where it draws a region's zone, whose
  /// changes a system update can move: under another, its capture is kept as it was.
  var tzdb: String?
  /// Whether its try traps, ending the test process: its first run only says so, and the next
  /// replays the crashing try in child processes and shrinks it, so it runs twice, its files in a
  /// folder of its own, and the second run is held.
  var crashes = false
}

extension Failing {
  /// The version of the tz database here.
  static var tzdb: String { TimeZone.timeZoneDataVersion }

  /// Whether this is Swift 6.4 or newer.
  static var onNewerSwift: Bool {
    #if compiler(>=6.4)
      true
    #else
      false
    #endif
  }
}

/// A test framework a page's property runs in.
enum Framework {
  case swiftTesting, xctest
}

/// The systems the docs are captured on, each the same unless a capture says it's one's alone.
enum Platform: Equatable {
  case macOS, linux

  /// The system this run is on.
  static var current: Platform {
    #if os(macOS)
      .macOS
    #else
      .linux
    #endif
  }
}

/// Runs each of `failing` alone in a child process, and holds what Swift Testing printed of its
/// issue to `docs/output/<page>/<name>.txt`. A capture of the page's that no test here makes
/// fails, so one can't go stale.
func failures(_ page: String, _ failing: [Failing]) throws {
  var kept: Set<String> = []
  for property in failing {
    if property.olderSwift && Failing.onNewerSwift || property.only ?? .current != .current
      || property.tzdb ?? Failing.tzdb != Failing.tzdb
    {
      // Another system's capture, held when its run is: neither stale here nor made.
      kept.formUnion(["\(property.name).txt", "\(property.name).ansi"])
      continue
    }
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
  let (issues, block) =
    switch property.framework {
    case .swiftTesting:
      (
        printed.components(separatedBy: " recorded an issue at ").count - 1,
        Printed.issue(in: printed, of: property.test, shownAs: property.shownAs)
      )
    case .xctest:
      (
        printed.components(separatedBy: ": error: ").count - 1,
        Printed.failure(in: printed, of: property.test)
      )
    }
  guard issues == 1, let block else {
    Issue.record(
      "\(page)/\(property.name) didn't fail once alone, so a page can't show it:\n\(printed)")
    return ""
  }
  return Printed.masked(block)
}
