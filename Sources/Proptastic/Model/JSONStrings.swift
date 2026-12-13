extension JSONReader {
  /// A string's text, its escapes undone: a `\u` pair of surrogates is the one character they
  /// make, and a lone one the replacement character.
  mutating func string() throws(NotJSON) -> String {
    try expect("\"")
    var units: [UInt16] = []
    var text = ""
    while true {
      guard let byte = next else { throw wrong("'\"'") }
      at += 1
      if byte == UInt8(ascii: "\"") { break }
      if byte == UInt8(ascii: "\\") {
        try escape(&units, into: &text)
        continue
      }
      Self.flush(&units, into: &text)
      let start = at - 1
      while let unescaped = next, unescaped != UInt8(ascii: "\""), unescaped != UInt8(ascii: "\\") {
        at += 1
      }
      text += piece(start, at)
    }
    Self.flush(&units, into: &text)
    return text
  }

  /// The escape at the reader, after its `\`: a `\u` code unit is kept in `units`, to pair with
  /// the next, and anything else written to `text`.
  private mutating func escape(_ units: inout [UInt16], into text: inout String) throws(NotJSON) {
    guard let code = next, code < 0x80 else { throw wrong("an escape") }
    at += 1
    guard code != UInt8(ascii: "u") else {
      let hex = at + 4 <= bytes.count ? piece(at, at + 4) : ""
      guard let unit = UInt16(hex, radix: 16) else {
        throw wrong("four hex digits")
      }
      at += 4
      units.append(unit)
      return
    }
    Self.flush(&units, into: &text)
    text.unicodeScalars.append(Unicode.Scalar(Self.escaped[code] ?? code))
  }

  /// What each escape but `\u` stands for; any other character after `\` is itself.
  private static let escaped: [UInt8: UInt8] = [
    UInt8(ascii: "n"): 0x0A, UInt8(ascii: "t"): 0x09, UInt8(ascii: "r"): 0x0D,
    UInt8(ascii: "b"): 0x08, UInt8(ascii: "f"): 0x0C,
  ]

  /// The code units kept from `\u` escapes, written to `text` as the characters they make.
  private static func flush(_ units: inout [UInt16], into text: inout String) {
    guard !units.isEmpty else { return }
    text += String(decoding: units, as: UTF16.self)
    units.removeAll()
  }

  /// The line's text from byte `start` up to byte `end`, each on a character's edge.
  func piece(_ start: Int, _ end: Int) -> Substring {
    let utf8 = line.utf8
    let from = utf8.index(utf8.startIndex, offsetBy: start)
    return Substring(utf8[from..<utf8.index(from, offsetBy: end - start)])
  }
}
