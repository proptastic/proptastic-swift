// Every word of the vocabulary has an example in the doc comment of a declaration that spells it,
// one the reference shows (the contract's D9, decision 186): the words read from the contract
// pinned in contract/, the declarations from the library's sources, as the generator reads them.
import DocExamples
import Foundation
import Testing

@Suite struct WordsTests {
  /// The repository's root, the library's.
  static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

  /// The pinned contract.
  static func contract() throws -> [String: Any] {
    let data = try Data(contentsOf: root.appending(path: "contract/v1.json"))
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  /// The contract's words, but those it marks planned, which no edition has yet (decision 78).
  static func words() throws -> [String] {
    let words = try #require(try contract()["words"] as? [[String: Any]])
    let built = words.filter { $0["status"] as? String != "planned" }
    return built.compactMap { $0["word"] as? String }
  }

  /// Every public function, property and macro of the library's modules, but the compiler
  /// plugin's, which no author calls.
  static func declarations() throws -> [Declaration] {
    let sources = root.appending(path: "Sources")
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    var declarations: [Declaration] = []
    while let file = files?.nextObject() as? URL {
      guard file.pathExtension == "swift", !file.path.contains("/ProptasticMacrosPlugin/") else {
        continue
      }
      declarations += try Declarations.read(String(contentsOf: file, encoding: .utf8))
    }
    return declarations
  }

  @Test func everyWordSwiftHasAnExampleInADeclarationThatSpellsIt() throws {
    let declarations = try Self.declarations()
    let declared = Set(declarations.map(\.name))
    let shown = Set(declarations.filter { $0.documented && $0.hasExample }.map(\.name))
    let words = try Self.words()
    #expect(words.contains("forAll") && declared.contains("forAll"))
    let missing = words.filter { declared.contains($0) && !shown.contains($0) }
    #expect(
      missing.isEmpty,
      """
      words with no example: give each an ```swift listing in the doc comment of a declaration \
      that spells it, one the reference shows: \(missing)
      """)
  }

  /// A word is spelled in Swift as the contract writes it, so the check above reads each as it is.
  @Test func swiftSpellsEachWordAsTheContractDoes() throws {
    let casing = try #require(try Self.contract()["casing"] as? [String: String])
    #expect(casing["swift"] == "camelCase")
  }
}
