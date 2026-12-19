// How the generator reads a file's doc comments: each listing, its language and its lines, and the
// declaration whose comment shows it.
import DocExamples
import Testing

/// `lines`, a file's, as one text.
func file(_ lines: String...) -> String {
  lines.joined(separator: "\n")
}

@Suite struct ListingsTests {
  @Test func aListingIsItsLinesWithoutTheCommentOrTheFencesIndentation() throws {
    let text = file(
      "  /// Draws.", "  ///", "  /// ```swift", "  /// let xs = [1]", "  /// for x in xs {",
      "  ///   print(x)", "  /// }", "  /// ```", "  func draws() {}")
    let comments = try DocComments.read(text)
    #expect(comments.count == 1)
    #expect(comments.first?.first == 1)
    #expect(comments.first?.last == 8)
    let listing = Listing(
      language: "swift", line: 4, lines: ["let xs = [1]", "for x in xs {", "  print(x)", "}"])
    #expect(comments.first?.listings == [listing])
  }

  @Test func aTextListingIsntAnExample() throws {
    let text = file(
      "/// ```text", "/// 1 to 9   71", "/// ```", "/// ```swift", "/// f()", "/// ```")
    let listings = try DocComments.read(text).flatMap(\.listings)
    #expect(listings.map(\.isExample) == [false, true])
    #expect(listings.map(\.line) == [2, 5])
  }

  @Test func aListingWithoutALanguageIsRefusedAtItsFence() {
    let text = file("/// Draws.", "/// ```", "/// f()", "/// ```")
    #expect(throws: Refusal(line: 2, Self.unsaid)) { try DocComments.read(text) }
  }

  @Test func aListingThatDoesntCloseIsRefusedAtItsFence() {
    let text = file("/// ```swift", "/// f()", "func f() {}")
    #expect(throws: Refusal(line: 1, "a listing whose fence doesn't close in its doc comment")) {
      try DocComments.read(text)
    }
  }

  @Test func aListingsLineIsAtMostAHundredColumns() throws {
    let edge = "/// " + String(repeating: "x", count: 96)
    #expect(try DocComments.read(file("/// ```swift", edge, "/// ```")).count == 1)
    #expect(throws: Refusal(line: 2, "a listing's line is wider than 100 columns")) {
      try DocComments.read(file("/// ```swift", edge + "x", "/// ```"))
    }
  }

  @Test func aDeclarationHasTheListingsOfTheCommentAboveItsAttributes() throws {
    let text = file(
      "/// Draws.", "/// ```swift", "/// f()", "/// ```", "@discardableResult",
      "public func f() -> Int { 1 }", "", "public var g: Int { 1 }")
    let declarations = try Declarations.read(text)
    #expect(declarations.map(\.name) == ["f", "g"])
    #expect(declarations.map(\.line) == [6, 8])
    #expect(declarations.map(\.hasExample) == [true, false])
    #expect(declarations.map(\.documented) == [true, true])
  }

  @Test func aDeclarationTheReferenceHidesIsntDocumented() throws {
    let text = file(
      "/// Hidden.", "@_documentation(visibility: internal)", "public func f() {}",
      "@_spi(Points) public static func g() {}", "func h() {}")
    let declarations = try Declarations.read(text)
    #expect(declarations.map(\.name) == ["f", "g"])
    #expect(declarations.map(\.documented) == [false, false])
  }

  /// What a listing without its language is told.
  static let unsaid =
    "a listing says its language after its fence: ```swift, or ```text for output"
}
