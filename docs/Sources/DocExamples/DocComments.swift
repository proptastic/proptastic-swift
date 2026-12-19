import Foundation

/// A file's doc comments, each with the listings it shows.
package enum DocComments {
  /// Each run of `///` lines in `text`, a Swift file, with its listings; refused where a listing
  /// doesn't say its language, doesn't close, or has a line wider than ``widest``.
  package static func read(_ text: String) throws(Refusal) -> [DocComment] {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    var comments: [DocComment] = []
    var index = 0
    while index < lines.count {
      guard commentText(lines[index]) != nil else {
        index += 1
        continue
      }
      let first = index
      while index < lines.count, commentText(lines[index]) != nil { index += 1 }
      let listings = try Fences.listings(in: lines[first..<index])
      comments.append(DocComment(first: first + 1, last: index, listings: listings))
    }
    return comments
  }
}

/// The listings in one doc comment, read fence by fence.
struct Fences {
  /// A listing's opening fence: its language, the listing's first line, and the fence's
  /// indentation, which each of its lines loses.
  struct Fence {
    let language: String
    let line: Int
    let indent: Int
  }

  /// The open listing's fence, nil between listings.
  var open: Fence?
  /// The open listing's lines so far.
  var body: [String] = []
  /// The listings closed so far.
  var listings: [Listing] = []

  /// The listings in `comment`, a run of `///` lines indexed by their line in the file from 0.
  static func listings(in comment: ArraySlice<Substring>) throws(Refusal) -> [Listing] {
    var fences = Fences()
    for index in comment.indices {
      try fences.read(comment[index], at: index + 1)
    }
    if let open = fences.open {
      throw Refusal(line: open.line - 1, "a listing whose fence doesn't close in its doc comment")
    }
    return fences.listings
  }

  /// Reads `source`, the file's line numbered `line`.
  mutating func read(_ source: Substring, at line: Int) throws(Refusal) {
    let text = commentText(source) ?? ""
    let indent = text.prefix { $0 == " " }.count
    let fence = text.dropFirst(indent).hasPrefix("```")
    guard let current = open else {
      if fence { try opened(by: text.dropFirst(indent + 3), at: line, indent: indent) }
      return
    }
    if fence {
      listings.append(Listing(language: current.language, line: current.line, lines: body))
      (open, body) = (nil, [])
    } else if source.count > widest {
      throw Refusal(line: line, "a listing's line is wider than \(widest) columns")
    } else {
      body.append(String(text.dropFirst(min(indent, current.indent))))
    }
  }

  /// Opens a listing in `language`, the text after its fence, on the line after `line`.
  mutating func opened(by language: Substring, at line: Int, indent: Int) throws(Refusal) {
    let language = language.trimmingCharacters(in: .whitespaces)
    guard !language.isEmpty else {
      throw Refusal(
        line: line, "a listing says its language after its fence: ```swift, or ```text for output")
    }
    open = Fence(language: language, line: line + 1, indent: indent)
  }
}
