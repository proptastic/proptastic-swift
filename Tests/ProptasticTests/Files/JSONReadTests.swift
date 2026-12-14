import Foundation
import Testing

@testable import Proptastic

/// `text`, read as JSON.
func readJSON(_ text: String) throws -> Any { try JSON.read(Data(text.utf8)) }

@Suite struct JSONReadTests {
  @Test func aStringThatStartsWithAByteOrderMarkKeepsIt() throws {
    // The JSON escapes the mark; the expected strings build it from its scalar, as SwiftLint
    // rightly refuses it written into a literal.
    let mark = String(Character(try #require(Unicode.Scalar(UInt32(0xFEFF)))))
    let read = try readJSON(#"["\ufeff.git", "a\ufeffb"]"#) as? [String]
    #expect(read == [mark + ".git", "a" + mark + "b"])
  }

  @Test func aNumberReadsAsAnyOfTheTypesItFits() throws {
    let numbers = try #require(
      try readJSON("[3, -4, 18446744073709551615, 0.25, -9007199254740993]") as? [Any])
    #expect(numbers[0] as? Int == 3 && numbers[0] as? Double == 3)
    #expect(numbers[1] as? Int == -4)
    #expect(numbers[2] as? UInt64 == .max)
    #expect(numbers[3] as? Double == 0.25)
    // Past a double's 2^53, a negative whole number holds only as an exact one.
    #expect(numbers[4] as? Int64 == -9_007_199_254_740_993)
  }

  @Test func eachKindReadsAsFoundationsValue() throws {
    let read = try #require(
      try readJSON(#"{"yes": true, "no": false, "none": null, "list": [{"a": "b"}]}"#)
        as? [String: Any])
    #expect(read["yes"] as? Bool == true && read["no"] as? Bool == false)
    #expect(read["none"] is NSNull)
    #expect((read["list"] as? [[String: String]]) == [["a": "b"]])
  }

  @Test func whatIsntJSONIsRefused() {
    #expect(throws: (any Error).self) { try readJSON("{") }
  }

  @Test func aDecoderThatRefusesIsThrownThroughNeverTrapped() {
    #expect(throws: (any Error).self) { try JSONRead(from: Refusing(container: false)) }
    #expect(throws: (any Error).self) { try JSONRead(from: Refusing(container: true)) }
  }
}

/// A decoder that refuses: no single value at all, or one that is none of JSON's kinds.
struct Refusing: Decoder, SingleValueDecodingContainer {
  /// Whether it gives a single value, which then decodes as nothing.
  let container: Bool
  var codingPath: [any CodingKey] { [] }
  var userInfo: [CodingUserInfoKey: Any] { [:] }

  /// What every decode throws.
  var refused: DecodingError {
    DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "refused"))
  }

  func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
    throw refused
  }

  func unkeyedContainer() throws -> any UnkeyedDecodingContainer { throw refused }

  func singleValueContainer() throws -> any SingleValueDecodingContainer {
    guard container else { throw refused }
    return self
  }

  func decodeNil() -> Bool { false }

  func decode<T: Decodable>(_ type: T.Type) throws -> T { throw refused }
}
