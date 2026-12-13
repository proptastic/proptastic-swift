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

  /// The case pairs a law's near draw swaps (decision 171) are the contract's table, line for
  /// line: its count, its Unicode version and the SHA-256 of its lines (E34).
  @Test func theCasePairsAreTheContracts() throws {
    let pairs = try #require(strings["casePairs"] as? [String: Any])
    #expect(pairs["unicode"] as? String == casePairsUnicode)
    let words = casePairsText.split(whereSeparator: \.isWhitespace)
    #expect(words.count == 2 * (try #require(pairs["count"] as? Int)))
    let lines = stride(from: 0, to: words.count, by: 2).map { at in
      "\(words[at]) \(words[at + 1])\n"
    }
    let digest = SHA256.hex(lines.joined(), digits: 64)
    #expect(digest == pairs["sha256"] as? String)
    #expect(otherCases.count * 2 == words.count)
  }
}
