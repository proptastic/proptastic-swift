/// RFC 4648's standard base64 alphabet, in index order.
private let standardAlphabet = Array(
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

/// RFC 4648's URL-safe base64 alphabet, in index order: `-` and `_` for `+` and `/`.
private let urlSafeAlphabet = Array(
  "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")

extension Bytes {
  /// The bytes as base64 text, as RFC 4648 writes it: the standard alphabet, padded, unless
  /// ``InBase64/urlSafe()`` or ``InBase64/unpadded()`` says. Each draw is the encoding of the bytes
  /// drawn, so shrinking shrinks the bytes and the text stays canonical.
  ///
  /// ```swift
  /// await forAll(bytes().inBase64()).check { text in
  ///   let data = try #require(Data(base64Encoded: text))
  ///   #expect(data.base64EncodedString() == text)
  /// }
  /// ```
  public func inBase64() -> InBase64 {
    InBase64(bytes: self, base64: Base64(isURLSafe: false, isPadded: true))
  }

  /// The bytes as hex text, two digits a byte, lower case or upper, lower the simplest.
  ///
  /// ```swift
  /// await forAll(bytes().inHex()).check { text in
  ///   #expect(text.count.isMultiple(of: 2))
  /// }
  /// ```
  public func inHex() -> InHex {
    InHex(bytes: self)
  }
}

/// Byte strings as base64 text: made by ``Bytes/inBase64()``.
public struct InBase64: Domain, Refusing {
  let bytes: Bytes
  let base64: Base64

  var refusal: String? { bytes.refusal }

  /// In the URL-safe alphabet, `-` and `_` for `+` and `/`, as URLs and JSON Web Tokens write it.
  public func urlSafe() -> InBase64 {
    InBase64(bytes: bytes, base64: Base64(isURLSafe: true, isPadded: base64.isPadded))
  }

  /// Without the `=` that pads the last group to four characters.
  public func unpadded() -> InBase64 {
    InBase64(bytes: bytes, base64: Base64(isURLSafe: base64.isURLSafe, isPadded: false))
  }

  /// Text a strict decoder must refuse, made from drawn bytes in this alphabet: non-zero pad bits
  /// where the last group has them, padding that's wrong, short, or there when this writes none, or
  /// a group cut off after its first character, such as `A` or `A=`, too few bits for a byte. Many
  /// decoders accept some of it, which is the point: a signature or a hash over the text then
  /// differs for the same bytes.
  ///
  /// ```swift
  /// await forAll(bytes().inBase64().nonCanonical()).check { text in
  ///   let data = Data(base64Encoded: text)
  ///   classify(data == nil, "refused")
  ///   if let data { #expect(data.base64EncodedString() != text) }
  /// }
  /// ```
  public func nonCanonical() -> NonCanonical {
    NonCanonical(bytes: bytes, base64: base64)
  }

  /// The bytes, then their encoding, which draws nothing.
  public func draw(_ source: Source) -> String {
    base64.encoded(source.draw(bytes))
  }
}

/// Byte strings as hex text: made by ``Bytes/inHex()``.
public struct InHex: Domain, Refusing {
  let bytes: Bytes

  var refusal: String? { bytes.refusal }

  /// Text a strict decoder must refuse, made from drawn bytes: their hex and a digit too many.
  ///
  /// ```swift
  /// await forAll(bytes().inHex().nonCanonical()).check { text in
  ///   #expect(!text.count.isMultiple(of: 2))
  /// }
  /// ```
  public func nonCanonical() -> NonCanonical {
    NonCanonical(bytes: bytes, base64: nil)
  }

  /// The bytes, then a flag for upper case, lower the simplest.
  public func draw(_ source: Source) -> String {
    hex(source.draw(bytes), source)
  }
}

/// Encoded text no encoder writes: made by ``InBase64/nonCanonical()`` and
/// ``InHex/nonCanonical()``.
public struct NonCanonical: Domain, Refusing {
  let bytes: Bytes
  /// The base64 the text is wrong in; nil for hex.
  let base64: Base64?

  var refusal: String? { bytes.refusal }

  /// The bytes, then what makes their text wrong: in base64, which way it's wrong, of three where
  /// the last group has pad bits and two where it has none, then a cut group's padding; in hex, the
  /// case.
  public func draw(_ source: Source) -> String {
    let drawn = source.draw(bytes)
    return base64?.malformed(drawn, source) ?? hex(drawn, source) + "0"
  }
}

/// `bytes`' hex, two digits a byte, then a flag for upper case.
private func hex(_ bytes: [UInt8], _ source: Source) -> String {
  let isUpper = source.flag(0.5)
  return bytes.map { byte in
    (byte < 16 ? "0" : "") + String(byte, radix: 16, uppercase: isUpper)
  }.joined()
}

/// Base64 in one of RFC 4648's two alphabets, padded or not. Foundation writes the standard one
/// alone on the systems proptastic supports, so both are written here.
struct Base64: Sendable {
  let isURLSafe: Bool
  let isPadded: Bool

  private var alphabet: [Character] { isURLSafe ? urlSafeAlphabet : standardAlphabet }

  /// `bytes` as this base64 writes them: each group of three bytes four digits, a last group of
  /// one or two bytes two or three, then `=` to four when padded.
  func encoded(_ bytes: [UInt8]) -> String {
    let padding = (3 - bytes.count % 3) % 3
    return digits(bytes) + String(repeating: "=", count: isPadded ? padding : 0)
  }

  /// `bytes` in this alphabet's digits, without padding.
  private func digits(_ bytes: [UInt8]) -> String {
    let alphabet = alphabet
    var text = ""
    for start in stride(from: 0, to: bytes.count, by: 3) {
      let group = bytes[start...].prefix(3)
      var bits = group.reduce(0) { bits, byte in bits << 8 | Int(byte) }
      bits <<= 8 * (3 - group.count)
      for digit in 0...group.count {
        text.append(alphabet[bits >> (18 - 6 * digit) & 0b111111])
      }
    }
    return text
  }

  /// Text a strict decoder must refuse, from `bytes`: pad bits first, where there are any, then
  /// padding, then a group cut off, so a saved choice keeps its meaning.
  func malformed(_ bytes: [UInt8], _ source: Source) -> String {
    let left = bytes.count % 3
    let way = left == 0 ? source.even(1) + 1 : source.even(2)
    switch way {
    case 0: return withPadBit(bytes, left)
    case 1: return wronglyPadded(bytes, left)
    default: return cutOff(bytes, left, source)
    }
  }

  /// `bytes`' text with the first unused bit of its last digit set: that digit is made from the
  /// last byte, the last group holding `left` bytes.
  private func withPadBit(_ bytes: [UInt8], _ left: Int) -> String {
    let last = Int(bytes[bytes.count - 1])
    let index = left == 1 ? (last & 0b11) << 4 | 0b1000 : (last & 0b1111) << 2 | 0b10
    let padding = isPadded ? String(repeating: "=", count: 3 - left) : ""
    return String(digits(bytes).dropLast()) + String(alphabet[index]) + padding
  }

  /// `bytes`' text with its padding wrong: one `=` short, or, where it has none, one `=` where none
  /// belongs or one too few or too many where some does.
  private func wronglyPadded(_ bytes: [UInt8], _ left: Int) -> String {
    let text = encoded(bytes)
    if text.hasSuffix("=") {
      return String(text.dropLast())
    }
    return text + (left == 2 ? "==" : "=")
  }

  /// The last group's first digit alone, or, where the groups are whole, one more digit, the first
  /// of either alphabet; then no padding, one `=`, or the three that fill the group.
  private func cutOff(_ bytes: [UInt8], _ left: Int, _ source: Source) -> String {
    let digits = digits(bytes)
    let cut = left == 0 ? digits + "A" : String(digits.dropLast(left))
    return cut + ["", "=", "==="][Int(source.even(2))]
  }
}
