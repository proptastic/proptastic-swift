// The snippets a page shows: each the code between `// snippet: <name>` and `// end snippet` in a
// Swift file of this package, moved left as far as its lines all go.
import Foundation
import Testing

enum Snippets {
  /// The widest a snippet's line may be: what a page's code column shows without scrolling.
  static let width = 80

  /// Every snippet in this package's Swift files, by name.
  static func all() throws -> [String: String] {
    var snippets: [String: String] = [:]
    for file in try sources() {
      regions(in: try String(contentsOf: file, encoding: .utf8), of: file.path, into: &snippets)
    }
    return snippets
  }

  /// The Swift files snippets may be in: the package's own and the quickstart's manifest, but for
  /// a build's and this target's support.
  static func sources() throws -> [URL] {
    let root = Docs.root.standardizedFileURL.path
    let found = FileManager.default.enumerator(atPath: root)?.compactMap { $0 as? String } ?? []
    return found.filter { path in
      path.hasSuffix(".swift") && !path.hasPrefix(".build/") && !path.contains("/.build/")
        && !path.contains("/Support/")
    }.sorted().map { Docs.root.appending(path: $0) }
  }

  /// Each snippet in `text` added to `snippets` by name, its lines moved left as far as they all go.
  static func regions(in text: String, of file: String, into snippets: inout [String: String]) {
    var open: (name: String, lines: [Substring])?
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
      let trimmed = line.drop { $0 == " " }
      if let region = open {
        guard trimmed == "// end snippet" else {
          open?.lines.append(line)
          continue
        }
        #expect(snippets[region.name] == nil, "two snippets named \(region.name)")
        snippets[region.name] = dedented(region.lines)
        open = nil
      } else if trimmed.hasPrefix("// snippet: ") {
        open = (String(trimmed.dropFirst("// snippet: ".count)), [])
      }
    }
    #expect(open == nil, "\(file) has a snippet with no end")
  }

  /// `lines` moved left as far as they all go, each without trailing spaces, the blank lines at
  /// the end taken off.
  static func dedented(_ lines: [Substring]) -> String {
    let indent =
      lines.filter { !$0.allSatisfy(\.isWhitespace) }
      .map { line in line.prefix { $0 == " " }.count }.min() ?? 0
    let body = lines.map { line in
      String(line.dropFirst(min(indent, line.prefix { $0 == " " }.count)))
        .replacing(/\s+$/, with: "")
    }
    var text = body.joined(separator: "\n")
    while text.hasSuffix("\n") { text.removeLast() }
    return text + "\n"
  }
}
