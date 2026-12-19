/// A Swift file of the library's, as the generator reads it.
package struct SourceFile: Sendable {
  /// Its absolute path, which a failure in one of its examples names.
  package let path: String
  /// Its path in its module's folder, which names its examples' suites.
  package let name: String
  /// Its text.
  package let text: String

  package init(path: String, name: String, text: String) {
    self.path = path
    self.name = name
    self.text = text
  }
}

/// A refusal in a file, said as a compiler says an error, so an editor takes it to the line.
package struct Located: Error, Sendable, CustomStringConvertible {
  /// The file's path.
  package let path: String
  /// What's wrong, and where in the file.
  package let refusal: Refusal

  package var description: String { "\(path):\(refusal.line): error: \(refusal.message)" }
}

/// The tests a module's examples become, in one file: each example in a suite of its own, named
/// for its file and line, each of its parts after a comment saying where it is in its doc comment,
/// so a failure, or code that doesn't build, leads back to the comment's line.
package enum Generated {
  /// The file of the tests of the examples in `sources`, `module`'s files: it imports Foundation,
  /// Testing, `Proptastic` and `module`, and what each example imports.
  package static func file(module: String, sources: [SourceFile]) throws(Located) -> String {
    var imports = ["Foundation", "Proptastic", module, "Testing"].map { "import \($0)" }
    var suites: [String] = []
    for source in sources {
      do {
        for listing in try DocComments.read(source.text).flatMap(\.listings)
        where listing.isExample {
          let example = try Example(listing)
          imports += example.parts.filter { $0.kind == .imports }.map { part in
            located(part, of: example, in: source)
          }
          suites.append(suite(of: example, in: source, module: module))
        }
      } catch {
        throw Located(path: source.path, refusal: error)
      }
    }
    let header =
      "// The examples of \(module)'s doc comments, written by doc-examples on every build."
    return ([header] + once(imports) + suites).joined(separator: "\n") + "\n"
  }

  /// The suite that runs `example`, from `source`, a file of `module`'s, named for the file and
  /// the line; and the XCTest cases it declares. An example that's only XCTest cases has no suite.
  static func suite(of example: Example, in source: SourceFile, module: String) -> String {
    let name = "\(module)/\(source.name):\(example.listing.line)"
    let identifier = "Example_" + String(name.map { $0.isLetter || $0.isNumber ? $0 : "_" })
    let (members, body) = (example.members, example.body)
    var lines = [""]
    if !members.isEmpty || !body.isEmpty {
      lines.append("@Suite(\(quoted(name))) struct \(identifier) {")
      lines += members.map { located($0, of: example, in: source) }
      if !body.isEmpty {
        lines.append("@Test func example() async throws {")
        lines += body.map { located($0, of: example, in: source) }
        lines.append("}")
      }
      lines.append("}")
    }
    lines += example.cases.map { located($0, of: example, in: source) }
    return lines.joined(separator: "\n")
  }

  /// `part`'s lines, after a comment saying where they are in `source`. Not a `#sourceLocation`,
  /// which would move `#filePath`, and with it the package a property's files and models are
  /// found in, to the library's.
  static func located(_ part: Part, of example: Example, in source: SourceFile) -> String {
    let line = example.listing.line + part.first
    return (["// \(source.path):\(line)"] + part.lines).joined(separator: "\n")
  }

  /// `text` as a Swift string literal.
  static func quoted(_ text: String) -> String {
    let escaped = text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"")
    return "\"\(escaped)\""
  }

  /// `lines` once each, in their first order.
  static func once(_ lines: [String]) -> [String] {
    var seen = Set<String>()
    return lines.filter { seen.insert($0).inserted }
  }
}
