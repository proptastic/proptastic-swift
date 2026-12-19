/// A public function, property or macro a file declares, read from the sources as swift-format
/// lays them out, as the contract's tests read the names an author writes.
package struct Declaration: Equatable, Sendable {
  /// Its name, as an author spells it.
  package let name: String
  /// Its line, counted from 1.
  package let line: Int
  /// Whether the reference shows it: it isn't `@_documentation(visibility: internal)` or `@_spi`.
  package let documented: Bool
  /// The listings its doc comment shows.
  package let listings: [Listing]

  /// Whether its doc comment shows an example.
  package var hasExample: Bool { listings.contains(where: \.isExample) }
}

/// The public declarations in a file.
package enum Declarations {
  /// A line that declares a public function, property or macro: attributes and modifiers, then
  /// its name.
  static var declaration: Regex<(Substring, name: Substring)> {
    #/
    ^ \s* (?: @\w+ (?: \( [^)]* \) )? \s+ )*
    public \s+
    (?: (?: static|class|final|nonisolated|mutating|override|convenience ) \s+ )*
    (?: func|var|let|macro ) \s+ `? (?<name> \w+ )
    /#
  }

  /// An attribute that keeps a declaration out of the reference.
  static var hidden: Regex<(Substring, level: Substring?)> {
    #/@_documentation\(visibility:\s*(?<level>internal|private)\)|@_spi\(/#
  }

  /// Each public function, property and macro `text`, a Swift file, declares, with its doc
  /// comment's listings: those of the `///` lines above it and its attributes.
  package static func read(_ text: String) throws(Refusal) -> [Declaration] {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    let comments = try DocComments.read(text)
    var declarations: [Declaration] = []
    for index in lines.indices {
      guard let match = try? declaration.firstMatch(in: lines[index]) else { continue }
      var above = index - 1
      while above >= 0, lines[above].drop(while: { $0 == " " }).hasPrefix("@") { above -= 1 }
      let attributes = lines[(above + 1)...index]
      let comment = comments.first { $0.last == above + 1 }
      declarations.append(
        Declaration(
          name: String(match.output.name), line: index + 1,
          documented: !attributes.contains { $0.contains(hidden) },
          listings: comment?.listings ?? []))
    }
    return declarations
  }
}
