import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticSerials

/// The contract's `calendar.serials`: each value at its date-time is its serial in that system,
/// and back (decision 85).
@Suite struct SerialsContractTests {
  let golden: [String: [[String: Any]]]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    let contract = try #require(json as? [String: Any])
    let calendar = try #require(contract["calendar"] as? [String: Any])
    let serials = try #require(calendar["serials"] as? [String: Any])
    golden = try #require(serials["golden"] as? [String: [[String: Any]]])
  }

  /// `text`, `2001-01-01T12:00`, as a day and a time on it.
  func parsed(_ text: String) throws -> DateTime {
    let parts = text.split(whereSeparator: { character in "-T:".contains(character) })
    let numbers = try parts.map { part in try #require(Int64(part)) }
    try #require(numbers.count == 5)
    let day = Day(year: numbers[0], month: numbers[1], day: numbers[2])
    return DateTime(day: day, nanos: (numbers[3] * 3_600 + numbers[4] * 60) * 1_000_000_000)
  }

  @Test func eachSerialIsTheContracts() throws {
    let systems: [String: Serial] = [
      "EXCEL_1900": .excel1900, "EXCEL_1904": .excel1904, "OLE_AUTOMATION": .oleAutomation,
    ]
    #expect(Set(golden.keys) == Set(systems.keys))
    for (name, pairs) in golden {
      let system = try #require(systems[name])
      #expect(!pairs.isEmpty)
      for pair in pairs {
        let when = try parsed(try #require(pair["at"] as? String))
        let serial = try #require(pair["serial"] as? Double)
        #expect(system.serial(of: when) == serial, "\(name) \(when)")
        #expect(system.dateTime(at: serial) == when, "\(name) \(serial)")
      }
    }
  }
}
