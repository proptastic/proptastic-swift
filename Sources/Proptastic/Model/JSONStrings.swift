extension JSONReader {
  /// A string's text, its escapes undone: a `\u` pair of surrogates is the one character they
  /// make, and a lone one the replacement character.
  mutating func string() throws(NotJSON) -> String {
    try expect("\"")
    var text = ""
    while true {
      let end = bytes[at...].firstIndex { byte in Self.ends.contains(byte) } ?? bytes.count
      text += piece(at, end)
      at = end
      guard let byte = next else { throw wrong("'\"'") }
      at += 1
      if byte == UInt8(ascii: "\"") { break }
      text += try escape()
    }
    return text
  }

  /// The escape at the reader, after its `\`, as the text it stands for.
  private mutating func escape() throws(NotJSON) -> String {
    guard let code = next, Unicode.Scalar(code).isASCII else { throw wrong("an escape") }
    at += 1
    guard code == UInt8(ascii: "u") else {
      return String(Unicode.Scalar(Self.escaped[code] ?? code))
    }
    guard let unit = hex(at) else { throw wrong("four hex digits") }
    at += 4
    // A trail surrogate after another code unit makes a character with it, or, after one that
    // leads none, the replacement character it would make alone.
    guard bytes[at...].starts(with: Array("\\u".utf8)),
      let trail = hex(at + 2), UTF16.isTrailSurrogate(trail)
    else { return String(decoding: [unit], as: UTF16.self) }
    at += 6
    return String(decoding: [unit, trail], as: UTF16.self)
  }

  /// The code unit the four hex digits from byte `start` give; nil when there aren't four there.
  private func hex(_ start: Int) -> UInt16? {
    let digits = bytes[min(start, bytes.count)...].prefix(4)
    guard digits.count == 4 else { return nil }
    return digits.reduce(UInt16?(0)) { unit, digit in
      guard let unit, let value = Character(Unicode.Scalar(digit)).hexDigitValue else { return nil }
      return unit * 16 + UInt16(value)
    }
  }

  /// What ends a run of a string's own text: its closing quote, or an escape.
  private static let ends: Set = [UInt8(ascii: "\""), UInt8(ascii: "\\")]

  /// What each escape but `\u` stands for; any other character after `\` is itself.
  private static let escaped: [UInt8: UInt8] = [
    UInt8(ascii: "n"): 0x0A, UInt8(ascii: "t"): 0x09, UInt8(ascii: "r"): 0x0D,
    UInt8(ascii: "b"): 0x08, UInt8(ascii: "f"): 0x0C,
  ]

  /// The line's text from byte `start` up to byte `end`, each on a character's edge.
  func piece(_ start: Int, _ end: Int) -> Substring {
    let utf8 = line.utf8
    let from = utf8.index(utf8.startIndex, offsetBy: start)
    return Substring(utf8[from..<utf8.index(from, offsetBy: end - start)])
  }
}
