import Foundation
import Testing

@testable import Proptastic

/// Every word and every setting of the contract is the Swift edition's, or a difference the
/// contract registers for Swift says why not: an item `word:<word>` or `setting:<variable>` of one
/// whose `editions` include Swift, absent, pending or spelled another way. So Swift's adoption,
/// which counts differences and scenarios, counts every word and setting too (SW10), as Java's
/// `ContractTest` and Rust's `tests/contract.rs` hold theirs.
///
/// A word is Swift's when a module an author imports declares it public, read from the sources as
/// swift-format lays them out: a line that starts `public func`, `var`, `let` or `macro`, with any
/// attributes before and modifiers between.
/// A symbol graph would say the same without reading layout, but it needs a build of its own for
/// each platform, which a test can't start; the sources are what the formatter holds. A setting is
/// Swift's when `Setting` reads its variable.
@Suite struct VocabularyContractTests {
  let contract: [String: Any]
  let publicNames: Set<String>

  init() throws {
    contract = try ContractTests().contract
    publicNames = try Self.publicNames(under: Self.root.appendingPathComponent("Sources"))
  }

  static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

  /// The compiler plugin's sources: what it declares public is the compiler's, never an author's.
  static let plugin = "ProptasticMacrosPlugin"

  /// The names every module but the plugin declares public, from each Swift file under `sources`,
  /// but in comments.
  static func publicNames(under sources: URL) throws -> Set<String> {
    let declaration =
      #/
      ^ \s* (?: @\w+ (?: \( [^)]* \) )? \s+ )*
      public \s+
      (?: (?<modifier> static|class|final|nonisolated|mutating|override|convenience ) \s+ )*
      (?: func|var|let|macro ) \s+ `? (?<name> \w+ )
      /#
    let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
    var names = Set<String>()
    while let file = files?.nextObject() as? URL {
      guard file.pathExtension == "swift", !file.path.contains("/\(plugin)/") else { continue }
      for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
        if let match = try declaration.firstMatch(in: line) {
          names.insert(String(match.output.name))
        }
      }
    }
    return names
  }

  /// The differences whose `editions` include Swift, each with its `kind`.
  var swiftsDifferences: [[String: Any]] {
    let differences = contract["differences"] as? [[String: Any]] ?? []
    return differences.filter { ($0["editions"] as? [String] ?? []).contains("swift") }
  }

  /// The names of `kind`'s items, `word` or `setting`, that Swift's differences of `kinds` list,
  /// or that all of Swift's list when `kinds` is nil.
  func registered(_ kind: String, of kinds: Set<String>? = nil) -> Set<String> {
    var names = Set<String>()
    for difference in swiftsDifferences {
      guard kinds?.contains(difference["kind"] as? String ?? "") ?? true else { continue }
      for item in difference["items"] as? [String] ?? [] where item.hasPrefix(kind + ":") {
        names.insert(String(item.dropFirst(kind.count + 1)))
      }
    }
    return names
  }

  /// The contract's words, but those it marks planned, which no edition has yet (decision 78).
  var words: Set<String> {
    let words = contract["words"] as? [[String: Any]] ?? []
    let built = words.filter { $0["status"] as? String != "planned" }
    return Set(built.compactMap { $0["word"] as? String })
  }

  @Test func theSourcesDeclareTheNamesAnAuthorWrites() {
    for name in ["forAll", "check", "example", "integers", "lists", "variable"] {
      #expect(publicNames.contains(name), "\(name)")
    }
    #expect(!publicNames.contains("expansion"), "the plugin's MacroExpansion method")
  }

  @Test func everyWordIsSwiftsOrARegisteredDifference() {
    #expect(words.contains("forAll"))
    let missing = words.subtracting(publicNames).subtracting(registered("word"))
    #expect(
      missing.isEmpty,
      """
      the contract's words Swift doesn't have: build them, or register each in the contract as an \
      item word:<word> of a Swift difference: \(missing.sorted())
      """)
  }

  @Test func everySettingIsReadOrARegisteredDifference() throws {
    let settings = try #require(contract["settings"] as? [String: Any])
    let variables = try #require(settings["variables"] as? [[String: Any]])
    let named = Set(variables.compactMap { $0["variable"] as? String })
    #expect(named.contains("PROPTASTIC_SEED"))
    let read = Set(Setting.allCases.map(\.variable))
    let missing = named.subtracting(read).subtracting(registered("setting"))
    #expect(
      missing.isEmpty,
      """
      the contract's settings Swift doesn't read: read them, or register each in the contract as \
      an item setting:<variable> of a Swift difference: \(missing.sorted())
      """)
  }

  /// Swift never has what an absent difference says it lacks (decision 86).
  @Test func noAbsentWordIsPublic() {
    let absent = registered("word", of: ["absent"])
    #expect(!absent.isEmpty)
    let built = absent.intersection(publicNames)
    #expect(built.isEmpty, "words Swift's absent differences say it lacks, which it has: \(built)")
  }
}
