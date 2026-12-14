/// Where an `Encodable` writes one value: a value written whole, or the items or members its
/// containers write into, each a slot of its own, read once the value has been written.
final class Slot {
  /// What its containers made it.
  enum Kind {
    case value, items, members
  }

  /// A member's name and the slot it's written into.
  struct Named {
    let name: String
    let slot: Slot
  }

  var kind = Kind.value
  /// The value written whole, for a slot of that kind: an object of no members until it is, as
  /// `JSONEncoder` writes a value that wrote nothing.
  var held = ModelJSON.object([])
  var items: [Slot] = []
  var members: [Named] = []

  /// What was written, as a model's JSON.
  var value: ModelJSON {
    switch kind {
    case .value: held
    case .items: .array(items.map(\.value))
    case .members: .object(members.map { one in ModelJSON.Member(one.name, one.slot.value) })
    }
  }

  /// A new slot after its items, for the next item.
  func item() -> Slot {
    let slot = Slot()
    items.append(slot)
    return slot
  }

  /// A new slot after its members, for the member `name`.
  func member(_ name: String) -> Slot {
    let slot = Slot()
    members.append(Named(name: name, slot: slot))
    return slot
  }

  /// `value` written through `ModelJSON.writing`, so a set, a map or an enum inside a value is
  /// written as one at the top would be.
  func write(_ value: some Encodable) throws {
    held = try ModelJSON.writing(value)
  }
}

/// The `Encoder` a model's JSON is written through: each container writes into its slot.
struct ModelEncoder: Encoder {
  let slot: Slot
  var codingPath: [any CodingKey] = []
  var userInfo: [CodingUserInfoKey: Any] { [:] }

  init(_ slot: Slot, at codingPath: [any CodingKey] = []) {
    self.slot = slot
    self.codingPath = codingPath
  }

  func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
    slot.kind = .members
    return KeyedEncodingContainer(ObjectContainer<Key>(slot: slot, codingPath: codingPath))
  }

  func unkeyedContainer() -> any UnkeyedEncodingContainer {
    slot.kind = .items
    return ArrayContainer(slot: slot, codingPath: codingPath)
  }

  func singleValueContainer() -> any SingleValueEncodingContainer {
    ValueContainer(slot: slot, codingPath: codingPath)
  }
}

/// A key for an item of an unkeyed container, by its place.
struct ItemKey: CodingKey {
  let place: Int
  var intValue: Int? { place }
  var stringValue: String { String(place) }

  init(_ place: Int) { self.place = place }
  init?(stringValue: String) { nil }
  init?(intValue: Int) { place = intValue }
}
