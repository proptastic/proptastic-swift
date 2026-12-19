import Foundation

/// The drawn bits of the high half: all but the version's 4.
private let highBits: UInt64 = (1 << 60) - 1

/// The drawn bits of the low half: all but the variant's 2.
private let lowBits: UInt64 = (1 << 62) - 1

/// The variant's bits, `10`, at the top of the low half: RFC 9562's.
private let variant: UInt64 = 1 << 63

/// UUIDs of version 4 and 7, version 4 first, Foundation's `UUID`: their version and variant set
/// by construction, so no draw is invalid; about one try in five, the nil UUID or the max. A
/// counterexample shrinks toward the UUID whose drawn bits are all zero,
/// `00000000-0000-4000-8000-000000000000`, still a version 4 (decision 82). Version 7's first 48
/// bits are a time in milliseconds; both versions draw them as bits.
///
/// ```swift
/// await forAll(uuids()).check { id in
///   #expect(UUID(uuidString: id.uuidString) == id)
/// }
/// ```
public func uuids() -> Uuids {
  Uuids()
}

/// UUIDs, Foundation's `UUID`: made by `uuids()`.
public struct Uuids: Domain {
  /// The version, then the bits, then whether an edge takes their place: so the nil UUID's
  /// choices are the anchor's and more, and a counterexample shrinks to the anchor, not to it.
  public func draw(_ source: Source) -> UUID {
    let version: UInt64 = source.even(1) == 0 ? 4 : 7
    let high = source.even(highBits)
    let low = source.even(lowBits)
    if source.edge(calendarEdgeShare) {
      let all: UInt64 = source.even(1) == 0 ? 0 : .max
      return uuid(all, all)
    }
    return uuid((high >> 12) << 16 | version << 12 | high & 0xFFF, variant | low)
  }
}

/// The UUID whose first 64 bits are `most` and last `least`, each most significant byte first.
private func uuid(_ most: UInt64, _ least: UInt64) -> UUID {
  let bytes = [most, least].flatMap { half in
    (0..<8).reversed().map { byte in UInt8(truncatingIfNeeded: half >> (8 * byte)) }
  }
  return UUID(
    uuid: (
      bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8],
      bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
    ))
}
