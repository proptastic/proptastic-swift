import Foundation

/// The zones `zones()` draws, as the contract's `calendar.zones` lists them: UTC; zones whose
/// summer and winter offsets differ by an hour, half an hour, or where standard time is the
/// summer's (Dublin); zones that aren't a whole hour from UTC; zones whose rules changed lately
/// (Mexico City, Apia, Casablanca); and one where some days had no midnight, as summer time began
/// at it (Sao Paulo, decision 153).
let zoneNames = [
  "UTC", "Europe/London", "America/New_York", "Europe/Dublin", "Australia/Lord_Howe",
  "America/St_Johns", "Pacific/Chatham", "Asia/Kolkata", "Asia/Kathmandu", "America/Mexico_City",
  "Pacific/Apia", "Africa/Casablanca", "America/Sao_Paulo",
]

/// Those the machine's tz database has, which is every one but on a system cut down to a few.
private let listedZones = zoneNames.compactMap(TimeZone.init(identifier:))

/// Region zones, each a `TimeZone`, from the contract's list, UTC first, so a counterexample
/// shrinks toward UTC: zones with summer time an hour, half an hour, or, as Dublin's rules say, the
/// winter's way round; zones that aren't a whole hour from UTC; and zones whose rules changed
/// lately. In `dateTimes().inZones(zones())` a zone's changes of offset are edges.
///
/// Their rules are Foundation's copy of the tz database, which a system update changes, so the same
/// seed can draw another moment on another machine: a failure that drew one names the copy's
/// version, `tzdb: 2026e` (decision 91). ``offsets()`` never changes.
///
/// ```swift
/// await forAll(dateTimes().inZones(zones())).check { zoned in
///   let offset = zoned.zone.secondsFromGMT(for: zoned.date)
///   #expect(abs(offset) <= 14 * 3_600)
/// }
/// ```
public func zones() -> Zones {
  Zones()
}

/// Region zones, each a `TimeZone`: made by `zones()`.
public struct Zones: Domain {
  /// One of the list, the first the simplest.
  public func draw(_ source: Source) -> TimeZone {
    let place = Int(source.choice(UInt64(listedZones.count - 1)))
    // All but the first, UTC, are regions.
    if place > 0 { source.drewRegionZone = true }
    return listedZones[place]
  }
}

/// The version of the tz database Foundation's zone rules come from, `2026e`.
let tzdb = TimeZone.timeZoneDataVersion

/// How far from a change of offset an edge is, in seconds, the nearest first: a second, an hour and
/// a day before or after it, the contract's `calendar.zoneEdgeSeconds`.
let zoneEdgeSeconds: [TimeInterval] = [-1, 1, -3_600, 3_600, -86_400, 86_400]

extension TimeZone {
  /// The next moment after `date` when the offset from UTC changes; nil when it never does again.
  /// Foundation also gives moments when only the zone's abbreviation changes, which aren't.
  func changesOffset(after date: Date) -> Date? {
    var next = nextDaylightSavingTimeTransition(after: date)
    while let at = next, secondsFromGMT(for: at) == secondsFromGMT(for: at - 1) {
      next = nextDaylightSavingTimeTransition(after: at)
    }
    return next
  }
}

/// Each zone's changes of offset in a domain's range, found from its rules the first time the zone
/// is drawn, never from a list.
final class Transitions: @unchecked Sendable {
  /// A zone's: whether its offset ever changes, which makes it a region's zone, not a fixed offset;
  /// and the changes whose every edge falls in the range, nearest the anchor first, the earlier of
  /// two as near.
  struct Found {
    let isRegion: Bool
    let edges: [Date]
  }

  private let lock = NSLock()
  private var found: [TimeZone: Found] = [:]
  /// The wall times in range, each a `Date` read in UTC; nil on a grid, which a second either side
  /// of a change is off.
  private let range: ClosedRange<Date>?

  /// The changes whose every edge is a wall time in `range`.
  init(in range: ClosedRange<Date>?) {
    self.range = range
  }

  /// `zone`'s.
  func of(_ zone: TimeZone) -> Found {
    lock.withLock {
      if let known = found[zone] { return known }
      let new = Found(
        isRegion: zone.changesOffset(after: .distantPast) != nil,
        edges: range.map { range in edges(zone, range) } ?? [])
      found[zone] = new
      return new
    }
  }

  private func edges(_ zone: TimeZone, _ range: ClosedRange<Date>) -> [Date] {
    var edges: [Date] = []
    // No offset is as much as a day, so a change three days outside the range has no edge in it.
    var next = zone.changesOffset(after: range.lowerBound - 3 * 86_400)
    while let at = next, at < range.upperBound + 3 * 86_400 {
      let walls = zoneEdgeSeconds.map { width in wall(of: at + width, in: zone) }
      if walls.allSatisfy(range.contains) { edges.append(at) }
      next = zone.changesOffset(after: at)
    }
    // Seconds from the reference date are seconds from the anchor.
    return edges.sorted { one, other in
      let (first, second) = (
        one.timeIntervalSinceReferenceDate, other.timeIntervalSinceReferenceDate
      )
      return (first.magnitude, first) < (second.magnitude, second)
    }
  }
}

/// The wall time `date` is in `zone`, a `Date` read in UTC.
func wall(of date: Date, in zone: TimeZone) -> Date {
  date + TimeInterval(zone.secondsFromGMT(for: date))
}
