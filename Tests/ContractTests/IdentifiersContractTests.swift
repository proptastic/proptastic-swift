import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticIdentifiers

/// The contract's `identifiers`: the countries `ibans()` and `isins()` draw, and each golden
/// identifier its body with the check that body makes (decision 98).
@Suite struct IdentifiersContractTests {
  let identifiers: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSON.read(Data(contentsOf: url))
    let contract = try #require(json as? [String: Any])
    identifiers = try #require(contract["identifiers"] as? [String: Any])
  }

  @Test func theCountriesAreTheContracts() {
    #expect(identifiers["ibanCountries"] as? [String] == ibanCountries)
    #expect(identifiers["isinCountries"] as? [String] == isinCountries)
  }

  @Test func eachGoldenIdentifierIsItsBodyAndItsCheck() throws {
    let golden = try #require(identifiers["golden"] as? [[String: String]])
    let kinds: [String: Identifier] = ["luhn": .luhn, "iban": .iban, "isin": .isin, "isbn": .isbn]
    #expect(Set(golden.compactMap { each in each["kind"] }) == Set(kinds.keys))
    for each in golden {
      let identifier = try #require(kinds[each["kind"] ?? ""])
      let value = try #require(each["value"])
      #expect(identifier.withCheck(try #require(each["body"])) == value, "\(each)")
      #expect(identifier.valid(value), "\(each)")
    }
  }
}
