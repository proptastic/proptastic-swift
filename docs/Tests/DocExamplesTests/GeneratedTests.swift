// How an example becomes a test: in a suite of its own, its parts where Swift allows them, each
// after a comment saying where it is.
import DocExamples
import Testing

/// The tests `lines`, one doc comment's in `Module/Area/File.swift`, become.
func generated(_ lines: String...) throws -> String {
  let text = lines.map { "/// " + $0 }.joined(separator: "\n")
  let source = SourceFile(path: "/library/Area/File.swift", name: "Area/File.swift", text: text)
  return try Generated.file(module: "Module", sources: [source])
}

@Suite struct GeneratedTests {
  @Test func anExampleIsATestsBodyInASuiteNamedForItsFileAndLine() throws {
    let text = try generated(
      "```swift", "struct Cents { let value: Int }", "", "let cents = Cents(value: 1)",
      "#expect(cents.value == 1)", "```")
    #expect(
      text == """
        // The examples of Module's doc comments, written by doc-examples on every build.
        import Foundation
        import Proptastic
        import Module
        import Testing

        @Suite("Module/Area/File.swift:2") struct Example_Module_Area_File_swift_2 {
        @Test func example() async throws {
        // /library/Area/File.swift:2
        struct Cents { let value: Int }

        // /library/Area/File.swift:4
        let cents = Cents(value: 1)
        // /library/Area/File.swift:5
        #expect(cents.value == 1)
        }
        }

        """)
  }

  @Test func anExampleWithAMacroHasItsDeclarationsInItsSuite() throws {
    let text = try generated(
      "```swift", "// A side.", "@Arbitrary", "enum Side { case buy, sell }", "",
      "await forAll(any(Side.self)).check { side in #expect(side == side) }", "```")
    #expect(
      text.contains(
        """
        struct Example_Module_Area_File_swift_2 {
        // /library/Area/File.swift:2
        // A side.
        @Arbitrary
        enum Side { case buy, sell }

        @Test func example() async throws {
        // /library/Area/File.swift:6
        await forAll
        """))
  }

  @Test func anExamplesImportsAreTheFilesAndAnXCTestCaseIsAtItsTop() throws {
    let text = try generated(
      "```swift", "#if PROPTASTIC", "  import ProptasticSync", "#else", "  import Synchronization",
      "#endif", "import XCTest", "", "final class SortTests: PropertyTestCase {",
      "  func testSorts() {}", "}", "```")
    #expect(
      text.contains(
        """
        import Testing
        // /library/Area/File.swift:2
        #if PROPTASTIC
          import ProptasticSync
        #else
          import Synchronization
        #endif
        // /library/Area/File.swift:7
        import XCTest

        """))
    #expect(!text.contains("@Suite"))
    #expect(
      text.hasSuffix(
        "// /library/Area/File.swift:9\nfinal class SortTests: PropertyTestCase {\n  func testSorts() {}\n}\n"
      ))
  }

  @Test func anExampleCantDeclareAnExtension() {
    #expect(throws: Located.self) {
      try generated("```swift", "struct Cents {}", "extension Cents: Equatable {}", "f()", "```")
    }
    let refused = Self.refusal {
      try generated("```swift", "struct Cents {}", "extension Cents: Equatable {}", "f()", "```")
    }
    #expect(refused?.refusal.line == 3)
    #expect(refused?.description.hasPrefix("/library/Area/File.swift:3: error: ") == true)
  }

  @Test func anExampleRunsSomething() {
    let refused = Self.refusal { try generated("```swift", "struct Cents {}", "```") }
    #expect(
      refused?.refusal
        == Refusal(
          line: 2,
          "an example runs something: a statement, a @Test or an XCTest case, not declarations alone"
        ))
  }

  @Test func aTestRunsAndATextListingIsntAnExample() throws {
    let text = try generated(
      "```swift", "@Test func sorts() { #expect([2, 1].sorted() == [1, 2]) }", "```", "```text",
      "sorts() passed", "```")
    #expect(text.contains("@Test func sorts()"))
    #expect(!text.contains("@Test func example()"))
    #expect(!text.contains("sorts() passed"))
  }

  /// What `generating` is refused for, or nil when it isn't.
  static func refusal(_ generating: () throws -> String) -> Located? {
    do {
      _ = try generating()
      return nil
    } catch {
      return error as? Located
    }
  }
}
