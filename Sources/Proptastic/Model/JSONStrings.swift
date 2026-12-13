extension JSONReader {
  /// A string's text, its escapes undone: a `\u` pair of surrogates is the one character they
  /// make, and a lone one the replacement character.
  mutating func string() throws(NotJSON) -> String {
    try expect("\"")
    var units: [UInt16] = []
    var text: [UInt8] = []
    while true {
      guard let byte = next else { throw wrong("'\"'") }
      at += 1
      if byte == UInt8(ascii: "\"") { break }
      guard byte == UInt8(ascii: "\\") else {
        Self.flush(&units, into: &text)
        text.append(byte)
        continue
      }
      try escape(&units, into: &text)
    }
    Self.flush(&units, into: &text)
    // Whole characters of the line, and those `\u` escapes make: valid UTF-8 throughout.
    return String(validating: text, as: UTF8.self) ?? ""
  }

  /// The escape at the reader, after its `\`: a `\u` code unit is kept in `units`, to pair with
  /// the next, and anything else written to `text`.
  private mutating func escape(_ units: inout [UInt16], into text: inout [UInt8]) throws(NotJSON) {
    guard let code = next else { throw wrong("an escape") }
    at += 1
    guard code != UInt8(ascii: "u") else {
      let hex = at + 4 <= bytes.count ? String(validating: bytes[at..<at + 4], as: UTF8.self) : ""
      guard let hex, let unit = UInt16(hex, radix: 16) else {
        throw wrong("four hex digits")
      }
      at += 4
      units.append(unit)
      return
    }
    Self.flush(&units, into: &text)
    text.append(Self.escaped[code] ?? code)
  }

  /// What each escape but `\u` stands for; any other character after `\` is itself.
  private static let escaped: [UInt8: UInt8] = [
    UInt8(ascii: "n"): 0x0A, UInt8(ascii: "t"): 0x09, UInt8(ascii: "r"): 0x0D,
    UInt8(ascii: "b"): 0x08, UInt8(ascii: "f"): 0x0C,
  ]

  /// The code units kept from `\u` escapes, written to `text` as the characters they make.
  private static func flush(_ units: inout [UInt16], into text: inout [UInt8]) {
    guard !units.isEmpty else { return }
    text += Array(String(decoding: units, as: UTF16.self).utf8)
    units.removeAll()
  }
}
