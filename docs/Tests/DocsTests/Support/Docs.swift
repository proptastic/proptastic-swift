// What the docs' tests share: where the package is, and holding what's kept to what a run made
// now. `PROPTASTIC_DOCS_WRITE=1` writes them again (`just docs-output`).
import Foundation
import Testing

/// The docs package: its folder, and whether this run writes what's kept rather than checks it.
enum Docs {
  /// `docs/` in the repository, found from this file's place in it.
  static let root = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()

  /// `docs/output`, where each page's captures are, by page.
  static var output: URL { root.appending(path: "output") }

  /// Whether this run writes what's kept, `PROPTASTIC_DOCS_WRITE=1`, rather than checks it.
  static var writing: Bool { ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_WRITE"] == "1" }

  /// The file's text, or nothing where there's no file.
  static func read(_ file: URL) -> String {
    (try? String(contentsOf: file, encoding: .utf8)) ?? ""
  }

  /// Holds `file` to `now`, or writes it when the docs are being written: `name` is what a failure
  /// calls it.
  static func hold(_ file: URL, to now: String, named name: String) throws {
    guard read(file) != now else { return }
    guard writing else {
      Issue.record("docs/\(name) isn't what the run makes now (just docs-output):\n\(now)")
      return
    }
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try now.write(to: file, atomically: true, encoding: .utf8)
  }

  /// Fails on a capture in `page`'s folder that none of `kept` makes, or takes it out when writing.
  static func stale(_ page: String, kept: Set<String>) throws {
    let folder = output.appending(path: page)
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    for name in names.sorted() where !kept.contains(name) {
      guard writing else {
        Issue.record("docs/output/\(page)/\(name) is no test's capture: take it off its page")
        continue
      }
      try FileManager.default.removeItem(at: folder.appending(path: name))
    }
  }
}
