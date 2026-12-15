// What proptastic's docs site shows for Swift, in one file: `docs/swift.json`, each snippet by
// name and each capture by `<page>/<name>`, which proptastic pins at a commit (its
// `scripts/pin-swift.sh`), as it pins the Rust edition's. So the site shows only Swift that
// compiles and runs here, on Linux and on a Mac, and only what it printed. `just docs-output`
// writes the file again.
import Foundation
import Testing

/// The export: `coloured`, each capture's run in colour where it has one (`<name>.ansi`), which
/// the site shows in its place; `outputs`, each capture; and `snippets`.
struct Export: Encodable {
  let coloured: [String: String]
  let outputs: [String: String]
  let snippets: [String: String]

  /// The file as it's written: keys sorted, two spaces a level, and a newline at the end.
  func written() throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    // JSONEncoder writes UTF-8, so the text is never missing.
    return (String(bytes: try encoder.encode(self), encoding: .utf8) ?? "") + "\n"
  }

  /// Each capture under `docs/output/` with the extension `kind`, `txt` or `ansi`, by
  /// `<page>/<name>`.
  static func outputs(_ kind: String) -> [String: String] {
    let root = Docs.output.standardizedFileURL.path
    let found = FileManager.default.enumerator(atPath: root)?.compactMap { $0 as? String } ?? []
    let files = found.filter { $0.hasSuffix(".\(kind)") }
    return Dictionary(
      uniqueKeysWithValues: files.map { file in
        (String(file.dropLast(kind.count + 1)), Docs.read(Docs.output.appending(path: file)))
      })
  }
}

@Suite struct ExportTests {
  @Test func theExportIsEverySnippetAndCapture() throws {
    let export = Export(
      coloured: Export.outputs("ansi"), outputs: Export.outputs("txt"),
      snippets: try Snippets.all())
    try Docs.hold(
      Docs.root.appending(path: "swift.json"), to: try export.written(), named: "swift.json")
  }

  /// The site shows a capture's run in colour in its place, so it must say just what the capture
  /// does: its colour taken out, it's the capture.
  @Test func eachColouredCaptureIsItsCapture() {
    let (outputs, coloured) = (Export.outputs("txt"), Export.outputs("ansi"))
    #expect(!coloured.isEmpty)
    for (name, text) in coloured {
      #expect(text.contains("\u{1b}"), "\(name).ansi has no colour")
      #expect(
        stripped(text) == outputs[name], "\(name).ansi, its colour taken out, isn't \(name).txt")
    }
  }

  @Test func everySnippetFitsThePage() throws {
    let wide = try Snippets.all().sorted { $0.key < $1.key }.flatMap { name, body in
      body.split(separator: "\n").filter { $0.count > Snippets.width }.map { "\(name): \($0)" }
    }
    #expect(
      wide.isEmpty,
      "lines wider than a page's \(Snippets.width) columns:\n\(wide.joined(separator: "\n"))")
  }

  @Test func aRegionIsItsLinesMovedLeft() {
    let text = "enum A {\n  // snippet: two\n  func b() {\n    c()  \n  }\n\n  // end snippet\n}\n"
    var snippets: [String: String] = [:]
    Snippets.regions(in: text, of: "A.swift", into: &snippets)
    #expect(snippets == ["two": "func b() {\n  c()\n}\n"])
  }

  @Test func strippingTakesOutOnlyTheColour() {
    let text = "\u{1b}[1;31mfailed\u{1b}[0m after \u{1b}[2m3\u{1b}[m tries \u{1b}[x \u{1b}["
    #expect(stripped(text) == "failed after 3 tries \u{1b}[x \u{1b}[")
  }

  @Test func theFenceTokenIsShownOneWay() {
    let text = "<<proptastic-data 1a2b3c4d>> <<proptastic-data nothex00>>"
    #expect(Printed.fenced(text) == "<<proptastic-data 0badc0de>> <<proptastic-data nothex00>>")
  }
}
