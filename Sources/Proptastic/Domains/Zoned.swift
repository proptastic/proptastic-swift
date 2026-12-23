import Foundation

/// A moment and the zone it's read in: what `dateTimes().inZones(…)` draws, as Foundation has no
/// zoned date-time of its own. Shown as `java.time` writes a ``ZonedDateTime``: the wall time, the
/// offset, and a region zone's name, `2001-01-01T00:00Z`, `2001-01-01T05:30+05:30`,
/// `2001-10-28T01:30+01:00[Europe/London]`. Two are equal when their moment and zone are, so the
/// same wall time at a zone's earlier and later offset are two values.
public struct ZonedDateTime: Hashable, Sendable, CustomStringConvertible {
  /// The moment.
  public let date: Date
  /// The zone it's read in.
  public let zone: TimeZone

  /// `date` read in `zone`.
  public init(date: Date, zone: TimeZone) {
    self.date = date
    self.zone = zone
  }

  /// Its wall time, offset and, in a region zone, the zone's name, as `java.time` writes them;
  /// a moment past the years `java.time` holds is written as `Date` writes it.
  public var description: String {
    let offset = zone.secondsFromGMT(for: date)
    let wall = DateTime(nearest: wall(of: date, in: zone))
    let placed = (wall.map(String.init(describing:)) ?? date.description) + offsetText(offset)
    return isFixed ? placed : placed + "[\(zone.identifier)]"
  }

  /// Whether its zone is a fixed offset, as `offsets()` draws, not a region's rules. Foundation
  /// reads the names `UTC` and `GMT` as the offset zero, as Java's `ZoneOffset.UTC` is, on every
  /// platform, so they show `Z` with no name; the region zone is `Etc/UTC`, `Z[Etc/UTC]`.
  var isFixed: Bool {
    TimeZone(secondsFromGMT: zone.secondsFromGMT()) == zone
  }
}

extension ZonedDateTime: WritesItself {
  /// How a pin writes it: `ZonedDateTime(date: Date(timeIntervalSinceReferenceDate: 0), zone:
  /// TimeZone(secondsFromGMT: 19800)!)`, or a region zone by its name.
  var written: Spelled {
    let zone =
      isFixed
      ? "TimeZone(secondsFromGMT: \(self.zone.secondsFromGMT()))!"
      : "TimeZone(identifier: \(Escaping.quoted(self.zone.identifier)))!"
    let date = "Date(timeIntervalSinceReferenceDate: \(date.timeIntervalSinceReferenceDate))"
    return .items(
      open: "ZonedDateTime(", items: [.text("date: " + date), .text("zone: " + zone)], close: ")")
  }
}

/// An offset as `java.time` writes one: `Z`, `+05:30`, or with its seconds, `-00:01:15`.
func offsetText(_ seconds: Int) -> String {
  guard seconds != 0 else { return "Z" }
  let size = seconds.magnitude
  let minutes = "\(seconds < 0 ? "-" : "+")\(padded(size / 3_600, 2)):\(padded(size / 60 % 60, 2))"
  return size % 60 == 0 ? minutes : minutes + ":" + padded(size % 60, 2)
}

/// The moments `zone` reads as the wall time `wall`, a `Date` read in UTC: one, or two where the
/// zone repeats it, the earlier first; where the zone skips it, the one a gap's length later.
func moments(reading wall: Date, in zone: TimeZone) -> [Date] {
  let nearby = Set(
    [-secondsPerDay, 0, secondsPerDay].map { shift in
      zone.secondsFromGMT(for: wall.addingTimeInterval(shift))
    })
  let held = nearby.filter { offset in
    zone.secondsFromGMT(for: wall.addingTimeInterval(-Double(offset))) == offset
  }
  // In a gap neither offset holds, and the one before it moves the wall time later by the gap.
  let offsets = held.isEmpty ? Array(nearby.sorted().prefix(1)) : held.sorted(by: >)
  return offsets.map { offset in wall.addingTimeInterval(-Double(offset)) }
}

/// The seconds in a day, either side of a wall time, where a zone's offsets before and after it
/// are found.
private let secondsPerDay: TimeInterval = 86_400

extension DateTimes {
  /// These date-times placed in a zone drawn from `zones`, after the date-time:
  /// `.inZones(offsets())` gives the same values on every machine, and `.inZones(zones())` finds
  /// where the clocks change, one try in five a second, an hour or a day from a change of the
  /// zone's offset, but not on the grid of `.every(…)`. A wall time the zone skips
  /// moves later by the gap; one it repeats takes the earlier offset, or, as a choice drawn at
  /// random, the later, so a counterexample shrinks toward the first zone, then the anchor, at
  /// the earlier offset (decisions 81 and 91). Provisional (decision 83).
  ///
  /// ```swift
  /// await forAll(dateTimes().inZones(offsets())).check { zoned in
  ///   #expect(zoned.zone.secondsFromGMT(for: zoned.date) % 60 == 0)
  /// }
  /// ```
  public func inZones<Zones: IntoDomain<TimeZone>>(_ zones: Zones) -> InZones<Zones.AsDomain> {
    let low = kept.low ?? DateTime(day: stamps.days.bounds.lowerBound, nanos: 0)
    let high = kept.high ?? DateTime(day: stamps.days.bounds.upperBound.plus(1), nanos: -1)
    let range = kept.step == nil && refusal == nil ? low.date...high.date : nil
    return InZones(dateTimes: self, zones: zones.asDomain, transitions: Transitions(in: range))
  }
}

/// Date-times placed in zones, each a ``ZonedDateTime``: made by `.inZones(…)`.
public struct InZones<Zones: Domain<TimeZone>>: Domain, Refusing {
  /// The wall times, each a `Date` read in UTC.
  let dateTimes: DateTimes
  /// The zones each is placed in.
  let zones: Zones
  /// Where each zone's offset changes, in the range.
  let transitions: Transitions

  var refusal: String? {
    dateTimes.refusal ?? Proptastic.refusal(of: zones)
  }

  /// A wall time, then a zone; in a region's zone, about one try in five an edge, a second, an hour
  /// or a day from a change of its offset, nearest the anchor first; else, where the zone repeats
  /// the wall time, whether it takes the later offset.
  public func draw(_ source: Source) -> ZonedDateTime {
    let mark = source.mark
    let wall = dateTimes.draw(source)
    let zoneMark = source.mark
    let zone = source.draw(zones)
    let transitions = transitions.of(zone)
    if transitions.isRegion {
      source.drewRegionZone = true
      let zoneChoices = source.drawn(since: zoneMark).map(\.value)
      if !transitions.edges.isEmpty && source.edge(calendarEdgeShare) {
        let edge = edge(source, zone, transitions.edges)
        let plain = plainChoices(of: edge, zone: zoneChoices)
        source.plainly(from: mark, source.checked(self, draws: edge, from: plain, same: ==))
        return edge
      }
    }
    let moments = moments(reading: wall, in: zone)
    let later = moments.count == 2 && source.flag(0.5)
    return ZonedDateTime(date: later ? moments[1] : moments[0], zone: zone)
  }

  /// One of `changes`, `zone`'s changes of offset, then how far from it.
  private func edge(_ source: Source, _ zone: TimeZone, _ changes: [Date]) -> ZonedDateTime {
    let change = changes[Int(source.even(UInt64(changes.count - 1)))]
    let width = zoneEdgeSeconds[Int(source.even(UInt64(zoneEdgeSeconds.count - 1)))]
    return ZonedDateTime(date: change + width, zone: zone)
  }

  /// The choices that draw `edge` with no edge: its wall time's, the zone's as `zone` drew it, no
  /// edge, then the later offset where the zone repeats the wall time and it's at that one.
  private func plainChoices(of edge: ZonedDateTime, zone: [UInt64]) -> [UInt64]? {
    let wall = wall(of: edge.date, in: edge.zone)
    guard let choices = DateTime(nearest: wall).flatMap(dateTimes.stamps.plainChoices(of:)) else {
      return nil
    }
    let isLater = moments(reading: wall, in: edge.zone)[0] != edge.date
    return choices + zone + [0] + (isLater ? [1] : [])
  }
}
