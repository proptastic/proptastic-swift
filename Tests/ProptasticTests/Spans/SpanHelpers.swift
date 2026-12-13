import Foundation
import Testing

@testable import Proptastic

/// Choices from `values`, each under `bound`.
func under(_ bound: UInt64, _ values: [UInt64]) -> [Choice] {
  values.map { value in Choice(value: value, bound: bound) }
}

/// Choices with no spans and no other forms, as written by hand.
func bare(_ choices: [Choice]) -> Typed { Typed(choices: choices) }

/// The list at `path` in the pinned copy of the contract: `contractSection("shrinks", "traces")`.
func contractSection(_ path: String...) throws -> [[String: Any]] {
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  let data = try Data(contentsOf: root.appendingPathComponent("contract/v1.json"))
  var section: Any = try JSONSerialization.jsonObject(with: data)
  for key in path {
    section = try #require((section as? [String: Any])?[key], "\(key)")
  }
  return try #require(section as? [[String: Any]])
}
