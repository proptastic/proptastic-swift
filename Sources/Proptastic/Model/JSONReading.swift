extension ModelJSON {
  /// The value a line a model wrote holds, or what's wrong with it: `not JSON: expected … at <n>
  /// of <line>`. A whole number is kept as its every digit, at any size; any other number read as
  /// 64-bit floating point; an object's members kept in the order written.
  static func read(_ line: String) throws(NotJSON) -> ModelJSON {
    var reader = JSONReader(line)
    let value = try reader.value()
    reader.space()
    guard reader.at == reader.bytes.count else { throw reader.wrong("the end of the line") }
    return value
  }
}

/// What's wrong with a line that isn't JSON: what was expected, where.
struct NotJSON: Error, Equatable {
  let reason: String
}

/// Where reading a line has got to, a byte at a time.
struct JSONReader {
  let line: String
  let bytes: [UInt8]
  var at = 0

  init(_ line: String) {
    self.line = line
    bytes = Array(line.utf8)
  }

  /// The byte the reader is at, if the line hasn't ended.
  var next: UInt8? { at < bytes.count ? bytes[at] : nil }

  mutating func value() throws(NotJSON) -> ModelJSON {
    space()
    switch next {
    case UInt8(ascii: "{"): return try object()
    case UInt8(ascii: "["): return .array(try items())
    case UInt8(ascii: "\""): return .text(try string())
    case UInt8(ascii: "t"): return try word("true", .bool(true))
    case UInt8(ascii: "f"): return try word("false", .bool(false))
    case UInt8(ascii: "n"): return try word("null", .null)
    default: return try number()
    }
  }

  private mutating func object() throws(NotJSON) -> ModelJSON {
    at += 1
    var members: [ModelJSON.Member] = []
    space()
    if skipped("}") { return .object(members) }
    repeat {
      space()
      let name = try string()
      space()
      try expect(":")
      members.append(ModelJSON.Member(name, try value()))
      space()
    } while skipped(",")
    try expect("}")
    return .object(members)
  }

  private mutating func items() throws(NotJSON) -> [ModelJSON] {
    at += 1
    var items: [ModelJSON] = []
    space()
    if skipped("]") { return items }
    repeat {
      items.append(try value())
      space()
    } while skipped(",")
    try expect("]")
    return items
  }

  /// A number: a whole one as its digits, with no leading zero and no `-0`; else floating point.
  private mutating func number() throws(NotJSON) -> ModelJSON {
    let start = at
    while let byte = next, "+-0123456789.eE".utf8.contains(byte) { at += 1 }
    let said = String(validating: bytes[start..<at], as: UTF8.self) ?? ""
    if let whole = Self.whole(said) { return .whole(whole) }
    guard let number = Double(said) else { throw wrong("a value") }
    return .float(number)
  }

  /// A whole number's digits, `-?[0-9]+`, without leading zeros, and `0` for `-0`; nil for any
  /// other text.
  static func whole(_ text: String) -> String? {
    let digits = text.hasPrefix("-") ? text.dropFirst() : Substring(text)
    guard !digits.isEmpty, digits.allSatisfy(\.isASCIIDigit) else { return nil }
    let significant = digits.drop { digit in digit == "0" }
    if significant.isEmpty { return "0" }
    return (text.hasPrefix("-") ? "-" : "") + significant
  }

  private mutating func word(_ word: String, _ value: ModelJSON) throws(NotJSON) -> ModelJSON {
    guard bytes[at...].starts(with: word.utf8) else { throw wrong(word) }
    at += word.utf8.count
    return value
  }

  mutating func space() {
    while let byte = next, [0x20, 0x09, 0x0A, 0x0C, 0x0D].contains(byte) { at += 1 }
  }

  /// Steps over `wanted` when it's next, and says whether it was.
  mutating func skipped(_ wanted: Unicode.Scalar) -> Bool {
    guard next == UInt8(ascii: wanted) else { return false }
    at += 1
    return true
  }

  mutating func expect(_ wanted: Unicode.Scalar) throws(NotJSON) {
    guard skipped(wanted) else { throw wrong("'\(wanted)'") }
  }

  /// That the line isn't JSON: `expected` wasn't where the reader is.
  func wrong(_ expected: String) -> NotJSON {
    NotJSON(reason: "not JSON: expected \(expected) at \(at) of \(line)")
  }
}
