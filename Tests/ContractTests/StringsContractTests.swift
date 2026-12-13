import Foundation
import Testing

@testable import Proptastic

/// The contract's `strings`: its named alphabets (E27), and the whitespace and line breaks
/// `nonBlank()` and `singleLine()` know (decision 96).
@Suite struct StringsContractTests {
  let strings: [String: Any]

  init() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appendingPathComponent("contract/v1.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    let contract = try #require(json as? [String: Any])
    strings = try #require(contract["strings"] as? [String: Any])
  }

  /// The scalars the contract lists under `strings.<key>`, as hex code points.
  func listed(_ key: String) throws -> [Unicode.Scalar] {
    let points = try #require(strings[key] as? [String])
    return try points.map { point in
      try #require(UInt32(point, radix: 16).flatMap(Unicode.Scalar.init))
    }
  }

  @Test func theNamedAlphabetsAreTheContracts() throws {
    let named = try #require(strings["alphabets"] as? [String: String])
    let ours: [String: String] = [
      "DIGITS": .digits, "HEX_DIGITS": .hexDigits, "LOWERCASE": .lowercase,
      "UPPERCASE": .uppercase, "LETTERS": .letters, "ALPHANUMERIC": .alphanumeric,
      "PRINTABLE_ASCII": .printableASCII, "WHITESPACE": .whitespace,
    ]
    #expect(named == ours)
  }

  @Test func whitespaceAndLineBreaksAreTheContracts() throws {
    #expect(try listed("whitespace") == whitespaceScalars)
    #expect(try listed("lineBreaks") == lineBreaks)
  }
}
