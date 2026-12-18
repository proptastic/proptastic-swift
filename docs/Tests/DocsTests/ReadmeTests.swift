// The repository's README: the first Swift a reader sees, so it must compile, run and fail as it
// says. Each of its Swift blocks is marked with where it comes from, and held to it:
// `<!-- snippet: a b -->`, those snippets, a blank line between; `<!-- lines of snippet: a -->`,
// lines that snippet has, as a manifest's dependency is a few lines of it; and a text block under
// `<!-- capture: docs/output/page/name.txt -->`, that capture, the line its issue is at being the
// README's own: the `forAll` line of the block whose title is that file.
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
  @Test func eachSnippetBlockIsItsSnippets() throws {
    let snippets = try Snippets.all()
    for (block, names) in try Self.marked("snippet") {
      let named = try names.split(separator: " ").map { name in
        try #require(snippets[String(name)], "README: no snippet \(name)")
      }
      #expect(block.body == named.joined(separator: "\n"), "README's block of \(names)")
    }
  }

  @Test func eachLinesBlockIsInItsSnippet() throws {
    let snippets = try Snippets.all()
    for (block, name) in try Self.marked("lines of snippet") {
      let snippet = try #require(snippets[name], "README: no snippet \(name)")
      let lines = Set(snippet.split(separator: "\n").map(Self.unindented))
      for line in block.body.split(separator: "\n").map(Self.unindented) {
        #expect(lines.contains(line), "README: \(name) has no line \(line)")
      }
    }
  }

  @Test func eachCaptureBlockIsItsCapture() throws {
    let blocks = try Self.blocks()
    for (block, path) in try Self.marked("capture") {
      let capture = Docs.read(Docs.root.deletingLastPathComponent().appending(path: path))
      #expect(Self.located(block.body) == Self.located(capture), "README's block of \(path)")
      let (file, line) = try #require(Self.location(in: block.body), "README: \(path) has no line")
      let shown = try #require(blocks.first { $0.title?.hasSuffix("/\(file)") ?? false })
      let lines = shown.body.split(separator: "\n", omittingEmptySubsequences: false)
      #expect(lines.indices.contains(line - 1) && lines[line - 1].contains("forAll("))
    }
  }

  @Test func everySwiftBlockIsMarked() throws {
    for block in try Self.blocks() where block.language == "swift" {
      #expect(block.marker != nil, "README: a Swift block no test holds:\n\(block.body)")
    }
  }

  /// The README's blocks marked `kind`, each with what its marker names.
  static func marked(_ kind: String) throws -> [(Block, String)] {
    try blocks().compactMap { block in
      guard let marker = block.marker, marker.hasPrefix("\(kind): ") else { return nil }
      return (block, String(marker.dropFirst(kind.count + 2)))
    }
  }

  /// The README's fenced blocks, in order.
  static func blocks() throws -> [Block] {
    let readme = Docs.root.deletingLastPathComponent().appending(path: "README.md")
    let text = try String(contentsOf: readme, encoding: .utf8)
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
