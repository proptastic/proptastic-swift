import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticPaths

/// The contract's `paths`: the longest name, the devices, the code points HFS+ ignores, the
/// letters NFC and NFD write, and each profile's separator, other separator, hazards and edges
/// (decision 120, E32).
@Suite struct PathsContractTests {
  let paths: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    let contract = try #require(json as? [String: Any])
    paths = try #require(contract["paths"] as? [String: Any])
  }

  /// `text`, hex code points between spaces, `0065 0301`, as the code points they are.
  func fromHex(_ text: String) throws -> [Unicode.Scalar] {
    try text.split(separator: " ").map { hex in
      try #require(UInt32(hex, radix: 16).flatMap(Unicode.Scalar.init))
    }
  }

  /// `texts`, each as its code points: Swift's `==` takes NFC and NFD as equal.
  func scalars(_ texts: [String]) -> [[Unicode.Scalar]] {
    texts.map { text in Array(text.unicodeScalars) }
  }

  @Test func theNamesAreTheContracts() throws {
    #expect(paths["longest"] as? Int == longest)
    #expect(paths["devices"] as? [String] == devices)
    let said = try #require(paths["ignorables"] as? [String])
    #expect(try said.map(fromHex) == ignorables.map { ignorable in [ignorable] })
    let letters = try #require(paths["letters"] as? [[String: String]])
    #expect(try letters.map { letter in try fromHex(letter["nfc"] ?? "") } == composed)
    #expect(try letters.map { letter in try fromHex(letter["nfd"] ?? "") } == decomposed)
  }

  @Test func eachProfilesRulesAreTheContracts() throws {
    let profiles = try #require(paths["profiles"] as? [String: [String: Any]])
    let ours: [String: PathProfile] = ["posix": .posix, "windows": .windows, "portable": .portable]
    #expect(Set(profiles.keys) == Set(ours.keys))
    for (name, profile) in ours {
      let said = try #require(profiles[name])
      let rules = Rules.of(profile)
      #expect(said["separator"] as? String == String(rules.separator), "\(name)")
      #expect(said["other"] as? String == String(rules.other), "\(name)")
      #expect(said["hazards"] as? [String] == rules.hazards.map(\.rawValue), "\(name)")
      #expect(scalars(said["edges"] as? [String] ?? []) == scalars(rules.edges), "\(name)")
    }
  }

  @Test func eachIgnorableIsEscapedAndEachLetterOneCodePointOrTwo() {
    #expect(ignorables.allSatisfy(Escaping.escaped))
    for (one, two) in zip(composed, decomposed) {
      #expect(one.count == 1)
      #expect(two.count == 2 && ("a"..."z").contains(two[0]))
      #expect((0x300...0x36F).contains(two[1].value))
    }
  }
}
