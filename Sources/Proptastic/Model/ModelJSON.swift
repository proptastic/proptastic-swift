/// A JSON value as a model's protocol carries it (decision 33; the `modelJson` binding, E15):
/// whole numbers exact at any size, as their digits; other numbers as 64-bit floating point; an
/// object's members in the order written; and a set, written as an array but compared as a set.
/// The files' `JSON` writes only what proptastic writes; this one is a value a model said, or the
/// code's answer, and is read as well as written.
enum ModelJSON: Equatable, Sendable {
  case null
  case bool(Bool)
  /// A whole number's digits, with a `-` before them when it's below zero, and no leading zero.
  case whole(String)
  case float(Double)
  case text(String)
  case array([ModelJSON])
  /// What was marked a set: written as an array, compared as a set.
  case set([ModelJSON])
  case object([Member])

  /// One of an object's members: its name and its value.
  struct Member: Equatable, Sendable {
    let name: String
    let value: ModelJSON

    init(_ name: String, _ value: ModelJSON) {
      self.name = name
      self.value = value
    }
  }

  /// The value as a line of the protocol: compact JSON, nothing between its parts.
  var line: String { written(comma: ",", colon: ":") }

  /// The value as a failure shows it to people: JSON, with a space after each comma and colon.
  var shown: String { written(comma: ", ", colon: ": ") }

  /// The value written with `comma` between items and `colon` after a key.
  private func written(comma: String, colon: String) -> String {
    switch self {
    case .null: "null"
    case .bool(let value): value ? "true" : "false"
    case .whole(let digits): digits
    case .float(let value): Self.floating(value)
    case .text(let text): Self.quoted(text)
    case .array(let items), .set(let items):
      "["
        + items.map { item in item.written(comma: comma, colon: colon) }
        .joined(separator: comma) + "]"
    case .object(let members):
      "{"
        + members.map { member in
          Self.quoted(member.name) + colon + member.value.written(comma: comma, colon: colon)
        }.joined(separator: comma) + "}"
    }
  }

  /// The member `name` of an object, if this is one and has it: the last, where one is given
  /// twice, as a reader keeps the last.
  subscript(_ name: String) -> ModelJSON? {
    guard case .object(let members) = self else { return nil }
    return members.last { member in member.name == name }?.value
  }

  /// The text of a string, or the value written as JSON when it isn't one.
  var text: String {
    if case .text(let text) = self { return text }
    return line
  }

  /// The items of an array, none when this isn't one.
  var items: [ModelJSON] {
    switch self {
    case .array(let items), .set(let items): items
    default: []
    }
  }

  /// `text` as a JSON string: quoted, with `"`, `\`, the line breaks and tab escaped, and what a
  /// reader couldn't see as `\u` and its UTF-16 code units (decision 101), as every edition
  /// writes a model's string.
  static func quoted(_ text: String) -> String {
    var out = "\""
    for scalar in text.unicodeScalars {
      switch scalar {
      case "\"": out += "\\\""
      case "\\": out += "\\\\"
      case "\n": out += "\\n"
      case "\r": out += "\\r"
      case "\t": out += "\\t"
      case _ where Escaping.escaped(scalar): out += JSON.units(of: scalar)
      default: out.unicodeScalars.append(scalar)
      }
    }
    return out + "\""
  }
}
