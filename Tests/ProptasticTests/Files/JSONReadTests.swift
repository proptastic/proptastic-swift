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
    let numbers = try #require(try readJSON("[3, -4, 18446744073709551615, 0.25]") as? [Any])
    #expect(numbers[0] as? Int == 3 && numbers[0] as? Double == 3)
    #expect(numbers[1] as? Int == -4)
    #expect(numbers[2] as? UInt64 == .max)
    #expect(numbers[3] as? Double == 0.25)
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
}
