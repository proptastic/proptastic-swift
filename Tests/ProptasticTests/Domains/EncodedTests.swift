import Foundation
import Testing

@testable import Proptastic

@Suite struct EncodedTests {
  /// What a lenient decoder reads from `text`: each digit's six bits, pad bits and `=` ignored.
  func leniently(_ text: String) -> [UInt8] {
    let digits = text.replacing("-", with: "+").replacing("_", with: "/").filter { $0 != "=" }
    let kept = digits.dropLast(digits.count % 4 == 1 ? 1 : 0)
    let padding = String(repeating: "=", count: (4 - kept.count % 4) % 4)
    return Array(Data(base64Encoded: String(kept) + padding) ?? Data())
  }

  @Test func base64IsRFC4648sInEitherAlphabetPaddedOrNot() {
    let padded = Base64(isURLSafe: false, isPadded: true)
    let cases = [
      ("", ""), ("f", "Zg=="), ("fo", "Zm8="), ("foo", "Zm9v"), ("foob", "Zm9vYg=="),
      ("fooba", "Zm9vYmE="), ("foobar", "Zm9vYmFy"),
    ]
    for (bytes, text) in cases {
      #expect(padded.encoded(Array(bytes.utf8)) == text)
    }
    #expect(padded.encoded([0xfb, 0xff]) == "+/8=")
    let urlSafe = Base64(isURLSafe: true, isPadded: false)
    #expect(urlSafe.encoded([0xfb, 0xff]) == "-_8")
    #expect(urlSafe.encoded([0xfb, 0xff, 0xbf]) == "-_-_")
  }

  @Test func inBase64EncodesTheBytesDrawnAndDrawsNothingMore() throws {
    let text = "0/0 1/1 102/255 1/1 111/255 0/1"
    #expect(try replayed(bytes().inBase64(), text) == ("Zm8=", text))
    #expect(try replayed(bytes().inBase64().urlSafe().unpadded(), "0 1 251 1 255 0").value == "-_8")
    #expect(try replayed(bytes().inBase64().unpadded().urlSafe(), "0 1 251 1 255 0").value == "-_8")
    #expect(try replayed(bytes().inBase64().urlSafe(), "0 1 251 0").value == "-w==")
    #expect(try replayed(bytes().inBase64().unpadded(), "0 1 251 0").value == "+w")
  }

  @Test func inHexIsTwoDigitsAByteLowerCaseTheSimplest() throws {
    let lower = "0/0 1/1 202/255 1/1 254/255 0/1 0/1"
    #expect(try replayed(bytes().inHex(), lower) == ("cafe", lower))
    #expect(try replayed(bytes().inHex(), "0 1 202 1 254 0 1").value == "CAFE")
    #expect(try replayed(bytes().inHex(), "0 1 15 1 16 0").value == "0f10")
  }

  @Test func drawnTextIsAlwaysTheCanonicalEncoding() {
    for text in sampled(bytes().inBase64(), seed: 0x5eed, count: 500) {
      #expect(Data(base64Encoded: text)?.base64EncodedString() == text)
    }
    let hex = sampled(bytes().inHex(), seed: 0x5eed, count: 500)
    #expect(hex.contains { text in text != text.lowercased() })
    for text in hex {
      #expect(text.count.isMultiple(of: 2) && text.allSatisfy(\.isHexDigit))
      #expect(text == text.lowercased() || text == text.uppercased())
    }
  }

  @Test func aPadBitIsTheFirstUnusedBitOfTheLastDigit() throws {
    let padded = bytes().inBase64().nonCanonical()
    #expect(try replayed(padded, "0 1 0 0 0") == ("AI==", "0/0 1/1 0/255 0/1 0/2"))
    #expect(try replayed(padded, "0 1 255 0 0").value == "/4==")
    #expect(try replayed(padded, "0 1 0 1 0 0 0").value == "AAC=")
    #expect(try replayed(padded, "0 1 0 1 255 0 0").value == "AP+=")
    let unpadded = bytes().inBase64().urlSafe().unpadded().nonCanonical()
    #expect(try replayed(unpadded, "0 1 251 0 0").value == "-4")
  }

  @Test func wrongPaddingIsOneShortOrOneWhereNoneBelongs() throws {
    let padded = bytes().inBase64().nonCanonical()
    #expect(try replayed(padded, "0 1 0 0 1").value == "AA=")
    #expect(try replayed(padded, "0 1 0 1 0 0 1").value == "AAA")
    #expect(try replayed(padded, "") == ("=", "0/0 0/1 0/1"))
    #expect(try replayed(padded, "0 1 0 1 0 1 0 0").value == "AAAA=")
    let unpadded = bytes().inBase64().unpadded().nonCanonical()
    #expect(try replayed(unpadded, "0 1 0 0 1").value == "AA=")
    #expect(try replayed(unpadded, "0 1 0 1 0 0 1").value == "AAA==")
    #expect(try replayed(unpadded, "").value == "=")
  }

  @Test func aGroupIsCutOffAfterItsFirstDigit() throws {
    for base64 in [bytes().inBase64(), bytes().inBase64().unpadded()] {
      let cut = base64.nonCanonical()
      // One byte, 0x00, then the third way, then each padding.
      #expect(try replayed(cut, "0 1 0 0 2 0") == ("A", "0/0 1/1 0/255 0/1 2/2 0/2"))
      #expect(try replayed(cut, "0 1 0 0 2 1").value == "A=")
      #expect(try replayed(cut, "0 1 0 0 2 2").value == "A===")
      // Two bytes, of which the first digit's six bits stay.
      #expect(try replayed(cut, "0 1 255 1 0 0 2 0").value == "/")
      // Whole groups, then one digit more.
      #expect(try replayed(cut, "0 0 1 0").value == "A")
      #expect(try replayed(cut, "0 1 0 1 0 1 0 0 1 1").value == "AAAAA=")
    }
  }

  @Test func nonCanonicalBase64IsNeverTheCanonicalEncoding() {
    let padded = Base64(isURLSafe: false, isPadded: true)
    let urlSafe = Base64(isURLSafe: true, isPadded: false)
    for base64 in [padded, urlSafe] {
      let domain = InBase64(bytes: bytes(), base64: base64).nonCanonical()
      for text in sampled(domain, seed: 0x5eed, count: 500) {
        #expect(base64.encoded(leniently(text)) != text)
      }
    }
  }

  @Test func nonCanonicalHexHasADigitTooMany() throws {
    #expect(try replayed(bytes().inHex().nonCanonical(), "0 1 171 0 1").value == "AB0")
    #expect(try replayed(bytes().inHex().nonCanonical(), "").value == "0")
  }

  @Test func eachSaysItsBytesRefusal() {
    let wrong = bytes().ofSize(-1)
    let right = bytes()
    #expect(refusal(wrong.inBase64()) != nil && refusal(right.inBase64()) == nil)
    #expect(refusal(wrong.inHex()) != nil && refusal(right.inHex()) == nil)
    #expect(refusal(wrong.inHex().nonCanonical()) != nil)
    #expect(refusal(right.inBase64().nonCanonical()) == nil)
  }
}
