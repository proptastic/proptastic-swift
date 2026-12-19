/// A listing a doc comment shows: the lines between a fence, three backticks and a language, and
/// the fence that closes it, as a reader of the reference sees them.
package struct Listing: Equatable, Sendable {
  /// The fence's language: `swift` for an example, `text` for output.
  package let language: String
  /// Its first line's number in its file, counted from 1.
  package let line: Int
  /// Its lines, with the comment's `///` and the fence's indentation taken off.
  package let lines: [String]

  package init(language: String, line: Int, lines: [String]) {
    self.language = language
    self.line = line
    self.lines = lines
  }

  /// Whether it's an example, Swift the build runs, rather than output or prose.
  package var isExample: Bool { language == "swift" }
}

/// What's wrong with a file's doc comments, at a line counted from 1.
package struct Refusal: Error, Equatable, Sendable, CustomStringConvertible {
  /// The line it's at, counted from 1.
  package let line: Int
  /// What's wrong, as a sentence.
  package let message: String

  package init(line: Int, _ message: String) {
    self.line = line
    self.message = message
  }

  package var description: String { "\(line): \(message)" }
}

/// A run of `///` lines and the listings in it.
package struct DocComment: Equatable, Sendable {
  /// Its first line's number, counted from 1.
  package let first: Int
  /// Its last line's number, counted from 1.
  package let last: Int
  /// The listings it shows, in order.
  package let listings: [Listing]
}

/// The widest a line of a doc comment's listing may be: `.swift-format`'s line length, which the
/// formatter holds code to but not a comment's code.
package let widest = 100

/// The text of a `///` line after the slashes and the one space that follows them, or nil when
/// the line isn't a doc comment's.
func commentText(_ line: Substring) -> Substring? {
  let code = line.drop { $0 == " " }
  guard code.hasPrefix("///") else { return nil }
  let text = code.dropFirst(3)
  return text.hasPrefix(" ") ? text.dropFirst() : text
}
