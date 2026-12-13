/// A JSON value as the files write it: compact, an object's fields in the order given, so the
/// manifest's and the events' lines are byte for byte the other editions'. Foundation's encoder
/// orders keys its own way and escapes `/`, so the lines are written here.
enum JSON: Sendable {
  case null
  case bool(Bool)
  case number(Int)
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
  /// feed by their short escapes, and each other character a reader can't see by `\u` and four
  /// hex digits, as `escaped` says.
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
      case _ where escaped(scalar):
        let hex = String(scalar.value, radix: 16)
        out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out + "\""
  }

  /// Whether a string in an event writes `scalar` as an escape, so a drawn string can't hide or
  /// reorder what a person or an agent reads: a control (C0, DEL and C1), the line and paragraph
  /// separators, and the bidi controls. These are the characters Unicode never moves; the rest of
  /// the contract's `escaping`, format characters and unassigned code points by Unicode 16.0's
  /// table, comes with that table.
  static func escaped(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.value {
    case 0x00...0x1f, 0x7f...0x9f, 0x061c, 0x200e, 0x200f, 0x2028...0x202e, 0x2066...0x2069:
      true
    default: false
    }
  }
}
