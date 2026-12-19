import Foundation

/// The most minutes from UTC an offset is, either way.
private let mostMinutes: Int64 = 18 * 60

/// The edges, in minutes east of UTC, nearest UTC first, east before west where as near: UTC,
/// half and quarter hours, and the extremes in use and allowed.
private let offsetEdges: [Int64] = [0, -210, 330, 345, -570, -720, 765, 840, 1_080, -1_080]

/// Each fixed zone an offset can be, by its minutes from -18:00, west to east.
private let fixedZones = (-mostMinutes...mostMinutes).compactMap { minutes in
  TimeZone(secondsFromGMT: Int(minutes) * 60)
}

/// Fixed offsets from UTC, each a `TimeZone` of whole minutes from -18:00 to +18:00, the ones the
/// editions all hold; about one try in five an edge, UTC, +05:30, +05:45, -03:30, -09:30, +12:45,
/// +14:00, -12:00, +18:00 or -18:00, nearest UTC first. A counterexample shrinks toward UTC
/// (decision 81). Foundation has no offset of its own, so one is the zone that keeps it (S5).
///
/// ```swift
/// await forAll(offsets()).check { zone in
///   #expect(zone.secondsFromGMT() % 60 == 0)
/// }
/// ```
public func offsets() -> Offsets {
  Offsets()
}

/// Fixed offsets from UTC, each a `TimeZone`: made by `offsets()`.
public struct Offsets: Domain {
  /// The minutes east of UTC, from 0 outwards.
  let minutes = Whole(
    min: UInt128(bitPattern: Int128(-mostMinutes)) ^ signBit,
    max: UInt128(bitPattern: Int128(mostMinutes)) ^ signBit, zero: signBit)

  /// Whether it's an edge, and which; else its minutes, each as likely as another.
  public func draw(_ source: Source) -> TimeZone {
    let minutes =
      source.edge(calendarEdgeShare)
      ? offsetEdges[Int(source.even(UInt64(offsetEdges.count - 1)))]
      : Int64(Int128(bitPattern: self.minutes.evenly(source) ^ signBit))
    return fixedZones[Int(minutes + mostMinutes)]
  }
}
