import Foundation

extension ModelJSON {
  /// `value` as a model's JSON (the `modelJson` binding, E15), through its `Encodable`: every
  /// `FixedWidthInteger` up to `Int128` and `UInt128` an exact whole number, `Float` and `Double`
  /// floating point, a struct an object of its fields, an optional its value or `null`. An enum
  /// with associated values is tagged with its case, `{"deposit": {"amount": 5}}`, as `Codable`
  /// writes one, but for a case with none, which is its name alone, `"closed"`, and a case of
  /// unlabelled values, which holds them as Rust's does, one alone, several an array. A `Set` is
  /// written as a set, which a model's array is compared with in any order; a `Dictionary` is an
  /// object, its keys as strings. Or why it can't be written.
  static func written(_ value: any Encodable) throws(NotWritten) -> ModelJSON {
    do {
      return try writing(value)
    } catch let unwritable as NotWritten {
      throw unwritable
    } catch {
      throw NotWritten(reason: String(describing: error))
    }
  }

  /// `value` as `written` writes it, throwing what its `Encodable` threw.
  static func writing(_ value: any Encodable) throws -> ModelJSON {
    if let map = value as? any KeyedByText { return .object(try map.members()) }
    if forTLA, let said = value as? any TLAValue { return try TLA.json(of: said) }
    let slot = Slot()
    try value.encode(to: ModelEncoder(slot))
    let written = slot.value
    if value is any MarkedSet, case .array(let members) = written { return .set(members) }
    guard Mirror(reflecting: value).displayStyle == .enum else { return written }
    let untagged = untagged(written)
    guard forTLA, case .object(let tagged) = untagged, tagged.count == 1 else { return untagged }
    return tagged[0].value
  }

  /// Whether values are being written for a TLA+ spec (the `tlaValues` binding, E30): an enum's
  /// case without its tag, the values it holds alone, and a ``TLAValue`` as it says.
  @TaskLocal static var forTLA = false

  /// An enum's case as `Codable` wrote it, `{"case": {…}}`, with a case of no values as its name,
  /// and one of unlabelled values, `{"_0": …, "_1": …}`, holding them as one value or an array.
  private static func untagged(_ written: ModelJSON) -> ModelJSON {
    guard case .object(let tagged) = written, tagged.count == 1,
      case .object(let values) = tagged[0].value
    else { return written }
    let name = tagged[0].name
    if values.isEmpty { return .text(name) }
    guard values.map(\.name) == values.indices.map({ place in "_\(place)" }) else { return written }
    let held = values.count == 1 ? values[0].value : .array(values.map(\.value))
    return .object([Member(name, held)])
  }
}

/// Why a value couldn't be written as a model's JSON: what its `Encodable` threw, or a map's key
/// of a type no edition writes as a string.
struct NotWritten: Error, Equatable {
  let reason: String
}

/// A `Set`, which a model's JSON writes as a set.
protocol MarkedSet {}

extension Set: MarkedSet {}

/// A `Dictionary`, which a model's JSON writes as an object whatever its keys' type.
protocol KeyedByText {
  /// Its entries as an object's members, each key written as a string, in the keys' order.
  func members() throws -> [ModelJSON.Member]
}

extension Dictionary: KeyedByText where Key: Encodable, Value: Encodable {
  func members() throws -> [ModelJSON.Member] {
    let members = try map { key, value in
      ModelJSON.Member(try ModelJSON.key(key), try ModelJSON.writing(value))
    }
    return members.sorted(using: KeyPathComparator(\.name))
  }
}

extension ModelJSON {
  /// A map's key as the string it is in an object (decision 33): a string as it is, a whole
  /// number in decimal, a boolean as `true` or `false`, and an enum's case by its name. A key of
  /// any other type is refused, as no edition writes it the same way.
  static func key(_ key: any Encodable) throws -> String {
    switch try writing(key) {
    case .text(let text): return text
    case .whole(let digits): return digits
    case .bool(let value): return value ? "true" : "false"
    case let other:
      throw NotWritten(
        reason: "a map's key is written as a string, a number or an enum's name, not \(other.line)")
    }
  }
}
