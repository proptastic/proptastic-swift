/// Where an `Encodable` writes one value: a value written whole, or the items or members its
/// containers write into, each a slot of its own, read once the value has been written.
final class Slot {
  /// What's been written into it.
  enum Held {
    case value(ModelJSON)
    case items([Slot])
    case members([Named])
  }

  /// A member's name and the slot it's written into.
  struct Named {
    let name: String
    let slot: Slot
  }

  var held = Held.value(.null)

  /// What was written, as a model's JSON.
  var value: ModelJSON {
    switch held {
    case .value(let value): value
    case .items(let slots): .array(slots.map(\.value))
    case .members(let named):
      .object(named.map { one in ModelJSON.Member(one.name, one.slot.value) })
    }
  }

  /// A new slot after its items, for the next item.
  func item() -> Slot {
    let slot = Slot()
    if case .items(let slots) = held {
      held = .items(slots + [slot])
    } else {
      held = .items([slot])
    }
    return slot
  }

  /// A new slot after its members, for the member `name`.
  func member(_ name: String) -> Slot {
    let slot = Slot()
    let named = Named(name: name, slot: slot)
    if case .members(let all) = held {
      held = .members(all + [named])
    } else {
      held = .members([named])
    }
    return slot
  }

  /// `value` written through `ModelJSON.writing`, so a set, a map or an enum inside a value is
  /// written as one at the top would be.
  func write(_ value: some Encodable) throws {
    held = .value(try ModelJSON.writing(value))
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
    if case .members = slot.held {} else { slot.held = .members([]) }
    return KeyedEncodingContainer(ObjectContainer<Key>(slot: slot, codingPath: codingPath))
  }

  func unkeyedContainer() -> any UnkeyedEncodingContainer {
    if case .items = slot.held {} else { slot.held = .items([]) }
    return ArrayContainer(slot: slot, codingPath: codingPath)
  }

  func singleValueContainer() -> any SingleValueEncodingContainer {
    ValueContainer(slot: slot, codingPath: codingPath)
  }
}

/// A key for an item of an unkeyed container, by its place.
struct ItemKey: CodingKey {
  let intValue: Int?
  var stringValue: String { "\(intValue ?? 0)" }

  init(_ place: Int) { intValue = place }
  init?(stringValue: String) { nil }
  init?(intValue: Int) { self.intValue = intValue }
}
