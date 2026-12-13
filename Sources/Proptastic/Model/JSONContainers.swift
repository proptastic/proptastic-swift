/// An object's members, written into its slot: an optional member with no value as `null`, never
/// left out, as every edition writes one (decision 33).
struct ObjectContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
  let slot: Slot
  let codingPath: [any CodingKey]

  /// Writes `value`, as a model's JSON writes it, as the member `key`.
  private func put(_ value: ModelJSON, _ key: Key) {
    slot.member(key.stringValue).held = .value(value)
  }

  mutating func encodeNil(forKey key: Key) { put(.null, key) }
  mutating func encode(_ value: Bool, forKey key: Key) { put(.bool(value), key) }
  mutating func encode(_ value: String, forKey key: Key) { put(.text(value), key) }
  mutating func encode(_ value: Double, forKey key: Key) { put(.float(value), key) }
  mutating func encode(_ value: Float, forKey key: Key) { put(.float(Double(value)), key) }
  mutating func encode(_ value: Int, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: Int8, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: Int16, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: Int32, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: Int64, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: Int128, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: UInt, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: UInt8, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: UInt16, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: UInt32, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: UInt64, forKey key: Key) { put(.of(value), key) }
  mutating func encode(_ value: UInt128, forKey key: Key) { put(.of(value), key) }

  mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
    try slot.member(key.stringValue).write(value)
  }

  // The protocol's own requirement, for an optional `Bool` field: no choice of type here.
  // swiftlint:disable:next discouraged_optional_boolean
  mutating func encodeIfPresent(_ value: Bool?, forKey key: Key) {
    put(value.map(ModelJSON.bool) ?? .null, key)
  }
  mutating func encodeIfPresent(_ value: String?, forKey key: Key) {
    put(value.map(ModelJSON.text) ?? .null, key)
  }
  mutating func encodeIfPresent(_ value: Double?, forKey key: Key) {
    put(value.map(ModelJSON.float) ?? .null, key)
  }
  mutating func encodeIfPresent(_ value: Float?, forKey key: Key) {
    put(value.map { .float(Double($0)) } ?? .null, key)
  }
  mutating func encodeIfPresent(_ value: Int?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: Int8?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: Int16?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: Int32?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: Int64?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: Int128?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: UInt?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: UInt8?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: UInt16?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: UInt32?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: UInt64?, forKey key: Key) { put(.of(value), key) }
  mutating func encodeIfPresent(_ value: UInt128?, forKey key: Key) { put(.of(value), key) }

  mutating func encodeIfPresent<T: Encodable>(_ value: T?, forKey key: Key) throws {
    try slot.member(key.stringValue).write(value)
  }

  mutating func nestedContainer<NestedKey: CodingKey>(
    keyedBy keyType: NestedKey.Type, forKey key: Key
  ) -> KeyedEncodingContainer<NestedKey> {
    ModelEncoder(slot.member(key.stringValue), at: codingPath + [key]).container(keyedBy: keyType)
  }

  mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
    ModelEncoder(slot.member(key.stringValue), at: codingPath + [key]).unkeyedContainer()
  }

  mutating func superEncoder() -> any Encoder {
    ModelEncoder(slot.member("super"), at: codingPath)
  }

  mutating func superEncoder(forKey key: Key) -> any Encoder {
    ModelEncoder(slot.member(key.stringValue), at: codingPath + [key])
  }
}

/// An array's items, written into its slot one after another.
struct ArrayContainer: UnkeyedEncodingContainer {
  let slot: Slot
  let codingPath: [any CodingKey]

  var count: Int {
    guard case .items(let slots) = slot.held else { return 0 }
    return slots.count
  }

  /// Writes `value`, as a model's JSON writes it, as the next item.
  private func put(_ value: ModelJSON) {
    slot.item().held = .value(value)
  }

  mutating func encodeNil() { put(.null) }
  mutating func encode(_ value: Bool) { put(.bool(value)) }
  mutating func encode(_ value: String) { put(.text(value)) }
  mutating func encode(_ value: Double) { put(.float(value)) }
  mutating func encode(_ value: Float) { put(.float(Double(value))) }
  mutating func encode(_ value: Int) { put(.of(value)) }
  mutating func encode(_ value: Int8) { put(.of(value)) }
  mutating func encode(_ value: Int16) { put(.of(value)) }
  mutating func encode(_ value: Int32) { put(.of(value)) }
  mutating func encode(_ value: Int64) { put(.of(value)) }
  mutating func encode(_ value: Int128) { put(.of(value)) }
  mutating func encode(_ value: UInt) { put(.of(value)) }
  mutating func encode(_ value: UInt8) { put(.of(value)) }
  mutating func encode(_ value: UInt16) { put(.of(value)) }
  mutating func encode(_ value: UInt32) { put(.of(value)) }
  mutating func encode(_ value: UInt64) { put(.of(value)) }
  mutating func encode(_ value: UInt128) { put(.of(value)) }

  mutating func encode<T: Encodable>(_ value: T) throws {
    try slot.item().write(value)
  }

  mutating func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type)
    -> KeyedEncodingContainer<NestedKey>
  {
    ModelEncoder(slot.item(), at: codingPath + [ItemKey(count)]).container(keyedBy: keyType)
  }

  mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
    ModelEncoder(slot.item(), at: codingPath + [ItemKey(count)]).unkeyedContainer()
  }

  mutating func superEncoder() -> any Encoder {
    ModelEncoder(slot.item(), at: codingPath + [ItemKey(count)])
  }
}

/// One value, written into its slot.
struct ValueContainer: SingleValueEncodingContainer {
  let slot: Slot
  let codingPath: [any CodingKey]

  /// Writes `value`, as a model's JSON writes it.
  private func put(_ value: ModelJSON) {
    slot.held = .value(value)
  }

  mutating func encodeNil() { put(.null) }
  mutating func encode(_ value: Bool) { put(.bool(value)) }
  mutating func encode(_ value: String) { put(.text(value)) }
  mutating func encode(_ value: Double) { put(.float(value)) }
  mutating func encode(_ value: Float) { put(.float(Double(value))) }
  mutating func encode(_ value: Int) { put(.of(value)) }
  mutating func encode(_ value: Int8) { put(.of(value)) }
  mutating func encode(_ value: Int16) { put(.of(value)) }
  mutating func encode(_ value: Int32) { put(.of(value)) }
  mutating func encode(_ value: Int64) { put(.of(value)) }
  mutating func encode(_ value: Int128) { put(.of(value)) }
  mutating func encode(_ value: UInt) { put(.of(value)) }
  mutating func encode(_ value: UInt8) { put(.of(value)) }
  mutating func encode(_ value: UInt16) { put(.of(value)) }
  mutating func encode(_ value: UInt32) { put(.of(value)) }
  mutating func encode(_ value: UInt64) { put(.of(value)) }
  mutating func encode(_ value: UInt128) { put(.of(value)) }

  mutating func encode<T: Encodable>(_ value: T) throws {
    try slot.write(value)
  }
}

extension ModelJSON {
  /// A whole number, exactly, as its digits.
  static func of(_ value: some BinaryInteger) -> ModelJSON {
    .whole(String(value))
  }

  /// A whole number, exactly, as its digits; `null` when there's none.
  static func of(_ value: (some BinaryInteger)?) -> ModelJSON {
    value.map { whole in .whole(String(whole)) } ?? .null
  }
}
