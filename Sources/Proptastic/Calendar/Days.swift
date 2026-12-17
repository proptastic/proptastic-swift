/// The most days a refined domain's range spans: as many as `.exhaustively()` runs at most.
let mostListedDays: Int64 = 100_000

/// The first and last days a date domain draws, any bound taken between them: `java.time`'s
/// `LocalDate`'s, years -999,999,999 to 999,999,999, each day's midnight a `Date` holds exactly.
let dayLimits = (
  first: Day(year: -999_999_999, month: 1, day: 1),
  last: Day(year: 999_999_999, month: 12, day: 31)
)

/// Why a domain has no values, found as it's built: what its property says in place of running.
struct Refused: Error {
  let reason: String
}

/// Days a refinement leaves out: true for each day it leaves out.
typealias Leave = (Day) -> Bool

/// What every date domain draws by: the days in its range that its refinements allow, each by
/// its index from the anchor's, and about one try in five a calendar edge (decisions 79 and 80).
struct Days {
  let days: AllowedDays
  /// Each edge class's members, nearest the anchor first.
  let edges: [[Day]]
  /// The choices that draw each edge as one: its first class's, then its place in it.
  let asEdges: [Day: [UInt64]]
  /// Each draw's offset from the anchor's index, from 0 outwards.
  let offsets: Whole
  /// The index of the allowed day nearest the anchor.
  let anchor: Int64
  /// The range's first and last days, which its refinements may leave out.
  let bounds: ClosedRange<Day>

  /// Every day of the window: what a refused domain keeps, as it never draws.
  static let window = Days(
    .every(first: earliestDay, last: latestDay), bounds: earliestDay...latestDay)

  /// What a draw needs, worked out from the allowed days in the range `bounds`.
  init(_ days: AllowedDays, bounds: ClosedRange<Day>) {
    self.days = days
    self.bounds = bounds
    anchor = days.nearest(anchorDay)
    offsets = Whole(min: offsetKey(-anchor), max: offsetKey(days.count - 1 - anchor), zero: signBit)
    edges = CalendarEdges.of(days, anchor: anchorDay)
    asEdges = edgeChoices(edges)
  }

  /// The days from `low` to `high` that none of `leaving` leaves out, a domain written as
  /// `said`. A bound not said is the window's end, or a window's length past the other bound
  /// where it has left the window, within `dayLimits`: so `dates().atLeast(2200-01-01)` still
  /// draws. Refused with no day, or listing more than `.exhaustively()` runs.
  init(said: String, low: Day?, high: Day?, leaving: [Leave]) throws(Refused) {
    let width = latestDay.number - earliestDay.number
    let past = { (bound: Day, direction: Int64) in
      min(max(bound.plus(direction * width), dayLimits.first), dayLimits.last)
    }
    let first = low ?? (high.map { high in high < earliestDay ? past(high, -1) : earliestDay })
    let last = high ?? (low.map { low in low > latestDay ? past(low, 1) : latestDay })
    let lower = first ?? earliestDay
    let upper = last ?? latestDay
    let days = try allowed(said, lower, upper, leaving)
    self.init(days, bounds: lower...upper)
  }

  /// Whether it's an edge; an edge's class and its member; else its offset from the anchor, each
  /// as likely as another, as the calendar's edges are its own.
  /// An edge says the choices that draw it plainly, and a plain day that is an edge says its
  /// edge's, so a counterexample shrinks among its class, then out of it to any day nearer the
  /// anchor that fails (decision 80).
  func draw(_ source: Source) -> Day {
    let mark = source.mark
    if source.edge(calendarEdgeShare) {
      let members = edges[Int(source.even(UInt64(edges.count - 1)))]
      let edge = members[Int(source.even(UInt64(members.count - 1)))]
      source.plainly(from: mark, checked(source, edge, plainChoices(of: edge)))
      return edge
    }
    let day = days.at(anchor + Int64(Int128(bitPattern: offsets.evenly(source) ^ signBit)))
    source.asEdge(from: mark, checked(source, day, asEdges[day]))
    return day
  }

  /// The choices `from`, with their bounds, if they draw `day`: as `Source.checked` says.
  private func checked(_ source: Source, _ day: Day, _ from: [UInt64]?) -> [Choice]? {
    source.checked(domain { [self] replay in draw(replay) }, draws: day, from: from, same: ==)
  }

  /// The choices that draw `day` with no edge: no edge, then its offset from the anchor among
  /// the allowed days; nil for a day that isn't one.
  func plainChoices(of day: Day) -> [UInt64]? {
    let index = days.nearest(day)
    guard days.at(index) == day else { return nil }
    return offsets.choices(of: offsetKey(index - anchor)).map { offset in [0] + offset }
  }
}

/// The choices that draw each of `edges`' members as an edge, by the first class it's in: an edge,
/// the class, then the member's place.
private func edgeChoices(_ edges: [[Day]]) -> [Day: [UInt64]] {
  var choices: [Day: [UInt64]] = [:]
  for (kind, members) in edges.enumerated() {
    for (place, member) in members.enumerated() where choices[member] == nil {
      choices[member] = [1, UInt64(kind), UInt64(place)]
    }
  }
  return choices
}

/// A signed offset's key, as `Whole` orders them.
private func offsetKey(_ offset: Int64) -> UInt128 {
  UInt128(bitPattern: Int128(offset)) ^ signBit
}

/// The allowed days from `first` to `last`, refused when there are none, or a refined range is
/// wider than `.exhaustively()` runs.
private func allowed(_ said: String, _ first: Day, _ last: Day, _ leaving: [Leave]) throws(Refused)
  -> AllowedDays
{
  guard first <= last else {
    throw Refused(
      reason: """
        proptastic: \(said) has no values, because \(first) is after \(last).
        Swap the bounds, or drop one.
        """)
  }
  if leaving.isEmpty {
    return .every(first: first, last: last)
  }
  guard last.number - first.number < mostListedDays else {
    throw Refused(
      reason: "proptastic: \(said) lists the days it draws from, but its range has more than "
        + "100,000: bound it within 100,000 days")
  }
  let days = AllowedDays.listing(first, last) { day in !leaving.contains { leave in leave(day) } }
  guard days.count >= 1 else {
    throw Refused(reason: "proptastic: \(said) leaves no day to draw between \(first) and \(last)")
  }
  return days
}
