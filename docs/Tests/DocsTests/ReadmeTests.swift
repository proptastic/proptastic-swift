// The repository's README, and the API reference's landing pages, which DocC builds from the
// library's catalogs: the first Swift a reader sees, so it must compile, run and fail as it says.
// Each of their Swift blocks is marked with where it comes from, and held to it:
// `<!-- snippet: a b -->`, those snippets, a blank line between; `<!-- lines of snippet: a -->`,
// lines that snippet has, as a manifest's dependency is a few lines of it; and a text block under
// `<!-- capture: docs/output/page/name.txt -->`, that capture, the line its issue is at being the
// page's own: the `forAll` line of the block whose title is that file, or, on the landing page,
// where DocC takes no titles, of one of its Swift blocks.
import Foundation
import Testing

/// A fenced block of the README's: the marker above it, if any, its language and title, and
/// its lines.
struct Block {
  let marker: String?
  let language: String
  let title: String?
  let body: String
}

@Suite struct ReadmeTests {
  /// The pages held, from the repository's root: the README, and the reference's landing pages.
  static let pages = [
    "README.md", "Sources/Proptastic/Proptastic.docc/Proptastic.md",
    "Sources/ProptasticModels/ProptasticModels.docc/ProptasticModels.md",
    "Sources/ProptasticIdentifiers/ProptasticIdentifiers.docc/ProptasticIdentifiers.md",
    "Sources/ProptasticInternet/ProptasticInternet.docc/ProptasticInternet.md",
    "Sources/ProptasticMacros/ProptasticMacros.docc/ProptasticMacros.md",
    "Sources/ProptasticPaths/ProptasticPaths.docc/ProptasticPaths.md",
    "Sources/ProptasticSerials/ProptasticSerials.docc/ProptasticSerials.md",
    "Sources/ProptasticSync/ProptasticSync.docc/ProptasticSync.md",
  ]

  @Test(arguments: pages) func eachSnippetBlockIsItsSnippets(page: String) throws {
    let snippets = try Snippets.all()
    for (block, names) in try Self.marked("snippet", on: page) {
      let named = try names.split(separator: " ").map { name in
        try #require(snippets[String(name)], "\(page): no snippet \(name)")
      }
      #expect(block.body == named.joined(separator: "\n"), "\(page)'s block of \(names)")
    }
  }

  @Test(arguments: pages) func eachLinesBlockIsInItsSnippet(page: String) throws {
    let snippets = try Snippets.all()
    for (block, name) in try Self.marked("lines of snippet", on: page) {
      let snippet = try #require(snippets[name], "\(page): no snippet \(name)")
      let lines = Set(snippet.split(separator: "\n").map(Self.unindented))
      for line in block.body.split(separator: "\n").map(Self.unindented) {
        #expect(lines.contains(line), "\(page): \(name) has no line \(line)")
      }
    }
  }

  @Test(arguments: pages) func eachCaptureBlockIsItsCapture(page: String) throws {
    let blocks = try Self.blocks(on: page)
    for (block, path) in try Self.marked("capture", on: page) {
      let capture = Docs.read(Docs.root.deletingLastPathComponent().appending(path: path))
      #expect(Self.located(block.body) == Self.located(capture), "\(page)'s block of \(path)")
      let (file, line) = try #require(
        Self.location(in: block.body), "\(page): \(path) has no line")
      let titled = blocks.filter { $0.title?.hasSuffix("/\(file)") ?? false }
      let shown = titled.isEmpty ? blocks.filter { $0.language == "swift" } : titled
      #expect(
        shown.contains { block in
          let lines = block.body.split(separator: "\n", omittingEmptySubsequences: false)
          return lines.indices.contains(line - 1) && lines[line - 1].contains("forAll(")
        }, "\(page): \(file):\(line) isn't a forAll line it shows")
    }
  }

  @Test(arguments: pages) func everySwiftBlockIsMarked(page: String) throws {
    for block in try Self.blocks(on: page) where block.language == "swift" {
      #expect(block.marker != nil, "\(page): a Swift block no test holds:\n\(block.body)")
    }
  }

  /// The page's blocks marked `kind`, each with what its marker names.
  static func marked(_ kind: String, on page: String) throws -> [(Block, String)] {
    try blocks(on: page).compactMap { block in
      guard let marker = block.marker, marker.hasPrefix("\(kind): ") else { return nil }
      return (block, String(marker.dropFirst(kind.count + 2)))
    }
  }

  /// The page's fenced blocks, in order.
  static func blocks(on page: String) throws -> [Block] {
    let file = Docs.root.deletingLastPathComponent().appending(path: page)
    let text = try String(contentsOf: file, encoding: .utf8)
    var found: [Block] = []
    var marker: String?
    var open: (fence: Substring, lines: [Substring])?
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
      if let block = open {
        guard line == "```" else {
          open?.lines.append(line)
          continue
        }
        found.append(Self.block(block.fence, block.lines, marker))
        (marker, open) = (nil, nil)
      } else if let comment = line.wholeMatch(of: /<!-- (?<marker>.+) -->/) {
        marker = String(comment.output.marker)
      } else if line.hasPrefix("```") {
        open = (line.dropFirst(3), [])
      }
    }
    return found
  }

  /// The block opened by `fence`, its language and title, holding `lines`.
  static func block(_ fence: Substring, _ lines: [Substring], _ marker: String?) -> Block {
    let title = fence.firstMatch(of: /title="(?<title>[^"]+)"/).map { String($0.output.title) }
    let language = String(fence.prefix { $0 != " " })
    return Block(
      marker: marker, language: language, title: title,
      body: lines.map(String.init).joined(separator: "\n") + "\n")
  }

  /// `line` without the spaces before it: a manifest's line is shown out of its nesting.
  static func unindented(_ line: Substring) -> Substring {
    line.drop { $0 == " " }
  }

  /// `text` with each line's trailing spaces taken off, and the line an issue is at left out.
  static func located(_ text: String) -> String {
    text.split(separator: "\n", omittingEmptySubsequences: false)
      .map { line in line.replacing(/\s+$/, with: "") }
      .joined(separator: "\n")
      .replacing(/(?<file>\w+\.swift):(?<line>\d+):/) { match in "\(match.output.file):_:" }
  }

  /// The file and line the first issue in `text` is at.
  static func location(in text: String) -> (file: String, line: Int)? {
    guard let match = text.firstMatch(of: /(?<file>\w+\.swift):(?<line>\d+):/),
      let line = Int(match.output.line)
    else { return nil }
    return (String(match.output.file), line)
  }
}
