import Foundation
import Testing

@testable import Proptastic

/// The contract this edition keeps (proptastic/proptastic's contract/v1.json), read from the copy
/// pinned in contract/. `scripts/contract-pin-check.sh` checks the copy is the file
/// contract/pin.json names.
@Suite struct ContractTests {
  let contract: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    contract = try #require(json as? [String: Any])
  }

  @Test func swiftIsAnEditionOfTheContract() throws {
    let editions = try #require(contract["editions"] as? [String: Any])
    let swift = try #require(editions["swift"] as? [String: Any])
    #expect(swift["name"] as? String == "Swift")
  }

  @Test func everySettingReadIsOneTheContractNames() throws {
    let settings = try #require(contract["settings"] as? [String: Any])
    let variables = try #require(settings["variables"] as? [[String: Any]])
    let named = Set(variables.compactMap { $0["variable"] as? String })
    for setting in Setting.allCases {
      #expect(named.contains(setting.variable), "\(setting.variable) isn't in the contract")
    }
  }

  @Test func aSeedIsReadAsTheContractSays() throws {
    let settings = try #require(contract["settings"] as? [String: Any])
    let variables = try #require(settings["variables"] as? [[String: Any]])
    let seed = try #require(variables.first { $0["variable"] as? String == "PROPTASTIC_SEED" })
    #expect(seed["takes"] as? String == "`0x` and up to 16 hex digits")
    #expect(Seed(parsing: "0x" + String(repeating: "f", count: 16)) != nil)
    #expect(Seed(parsing: "0x" + String(repeating: "f", count: 17)) == nil)
  }

  /// Every example of the contract's choices grammar reads as its values and bounds, and writes
  /// as the contract says: its own text, unless it gives what a writer writes instead.
  @Test func choicesAreTheContractsGrammar() throws {
    let counterexamples = try #require(contract["counterexamples"] as? [String: Any])
    let grammar = try #require(counterexamples["choices"] as? [String: Any])
    let examples = try #require(grammar["examples"] as? [[String: Any]])
    #expect(!examples.isEmpty)
    for example in examples {
      let text = try #require(example["text"] as? String)
      let values = try #require(example["values"] as? [String])
      let bounds = try #require(example["bounds"] as? [String])
      let choices = try Choices(parsing: text)
      #expect(choices.choices.map { String($0.value) } == values, "\(text)")
      #expect(choices.choices.map { String($0.bound) } == bounds, "\(text)")
      #expect(choices.description == (example["writes"] as? String ?? text), "\(text)")
    }
  }
}
