/// A JSON value as the files write it: compact, an object's fields in the order given, so the
/// manifest's and the events' lines are byte for byte the other editions'. Foundation's encoder
/// orders keys its own way and escapes `/`, so the lines are written here.
enum JSON: Sendable {
  case null
  case bool(Bool)
  case number(Int)
  /// A number that may have a fraction, written as Rust's `serde_json` writes an `f64`: `5.0`,
  /// `0.1`, `1e21`; null where it isn't finite, as JSON has no infinity.
  case decimal(Double)
  case string(String)
  case array([JSON])
  /// Its fields in the order they're written.
  case object([(String, JSON)])

  /// The value as one line of compact JSON.
  var text: String {
    switch self {
    case .null: "null"
    case .bool(let value): String(value)
    case .number(let value): String(value)
    case .decimal(let value):
      value.isFinite ? decimalText(value) : "null"
    case .string(let value): Self.quoted(value)
    case .array(let values): "[" + values.map(\.text).joined(separator: ",") + "]"
    case .object(let fields):
      "{" + fields.map { Self.quoted($0) + ":" + $1.text }.joined(separator: ",") + "}"
    }
  }

  /// `text` as a string, or null when there's none.
  static func optional(_ text: String?) -> JSON {
    text.map(JSON.string) ?? .null
  }

  /// `text` as a JSON string: `"` and `\` escaped, a line feed, tab, return, backspace and form
  /// feed by their short escapes, and each other character a reader can't see, as `Escaping`
  /// says, by JSON's `\u` and four hex digits, one past the Basic Multilingual Plane as its two
  /// surrogates' (decision 17).
  static func quoted(_ text: String) -> String {
    var out = "\""
    for scalar in text.unicodeScalars {
      switch scalar {
      case "\"": out += "\\\""
      case "\\": out += "\\\\"
      case "\n": out += "\\n"
      case "\t": out += "\\t"
      case "\r": out += "\\r"
      case "\u{8}": out += "\\b"
      case "\u{c}": out += "\\f"
      case _ where Escaping.escaped(scalar): out += units(of: scalar)
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out + "\""
  }

  /// `scalar` as JSON's escapes of its UTF-16 code units: `\u202e`, or two for one past the
  /// Basic Multilingual Plane, `\udb40\udc01`.
  static func units(of scalar: Unicode.Scalar) -> String {
    String(scalar).utf16.map { unit in
      let hex = String(unit, radix: 16)
      return "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
    }.joined()
  }
}

/// A finite `value` as `serde_json` writes it: Swift's shortest digits, with its exponent's sign
/// and leading zero dropped, `1e16` and `1e-5` for Swift's `1e+16` and `1e-05`.
private func decimalText(_ value: Double) -> String {
  value.description.replacingOccurrences(of: "e+", with: "e")
    .replacingOccurrences(of: "e-0", with: "e-")
}
