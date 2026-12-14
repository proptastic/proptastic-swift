import Foundation

/// A JSON value as `JSONDecoder` reads it, which keeps every character of a string: Darwin's
/// `JSONSerialization` drops a U+FEFF that starts one, so `"\u{FEFF}.git"` would read as `".git"`
/// on a Mac and as itself on Linux.
enum JSONRead: Decodable {
  case null
  case bool(Bool)
  case number(NSNumber)
  case string(String)
  case array([JSONRead])
  case object([String: JSONRead])

  init(from decoder: Decoder) throws {
    let single = try decoder.singleValueContainer()
    if single.decodeNil() {
      self = .null
    } else if let bool = try? single.decode(Bool.self) {
      self = .bool(bool)
    } else if let number = JSONRead.number(single) {
      self = .number(number)
    } else if let string = try? single.decode(String.self) {
      self = .string(string)
    } else if let array = try? single.decode([JSONRead].self) {
      self = .array(array)
    } else {
      self = .object(try single.decode([String: JSONRead].self))
    }
  }

  /// The number `single` holds, as exactly as it can: a whole number as one, else a double; nil
  /// when it holds no number.
  private static func number(_ single: SingleValueDecodingContainer) -> NSNumber? {
    if let whole = try? single.decode(Int64.self) { return NSNumber(value: whole) }
    if let unsigned = try? single.decode(UInt64.self) { return NSNumber(value: unsigned) }
    return (try? single.decode(Double.self)).map { double in NSNumber(value: double) }
  }

  /// It as `JSONSerialization` gives it: `NSNull`, a `Bool`, an `NSNumber`, a `String`, `[Any]` or
  /// `[String: Any]`.
  var value: Any {
    switch self {
    case .null: return NSNull()
    case .bool(let bool): return bool
    case .number(let number): return number
    case .string(let string): return string
    case .array(let array): return array.map(\.value)
    case .object(let object): return object.mapValues(\.value)
    }
  }
}

extension JSON {
  /// `data`, read as JSON into Foundation's values as `JSONSerialization` reads it, but keeping
  /// every character of every string on every platform.
  static func read(_ data: Data) throws -> Any {
    try JSONDecoder().decode(JSONRead.self, from: data).value
  }
}
