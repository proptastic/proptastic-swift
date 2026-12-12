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
}
