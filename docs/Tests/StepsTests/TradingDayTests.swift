// "From design to code", what the spec leaves out: the desk through a day of releases and slow
// fills, which the spec, with one desk that fills at once, never takes.
import Proptastic
import Reservation
import Testing

/// How a release opens the desk again, from the position the market has filled, on the day's
/// clock: `ReservationDesk.reopened`, or a desk that starts as new.
typealias Reopens = (_ position: Int, _ quantity: Int, _ limit: Int, ManualClock) ->
  ReservationDesk

/// An order out at the market, and when it was sent.
struct Sent {
  let order: String
  let at: Duration
}

/// A day on the floor, as the spec doesn't see it: releases restart the desk, and the market takes
/// its time. The spec gives a desk one life and fills an order the moment it's executed; a real
/// day has both, and each is a way past the limit.
struct TradingDay: CustomStringConvertible {
  static let start = 80
  static let quantity = 15
  static let limit = 100

  let clock = ManualClock()
  let reopens: Reopens
  var placed: Set<String> = []
  /// The orders out at the market, the first sent first.
  var sent: [Sent] = []
  var desk: ReservationDesk
  var filled = 0

  /// A day whose desk opens at the start, and after each release as `reopens` opens it.
  init(_ reopens: @escaping Reopens) {
    self.reopens = reopens
    desk = ReservationDesk(
      start: Self.start, quantity: Self.quantity, limit: Self.limit, clock: clock)
  }

  // snippet: trading-day
  /// A worker places an order, once a day, and sends it to the market
  /// once the desk approves it.
  mutating func reserve(_ order: String) throws {
    guard placed.insert(order).inserted else { return }
    try desk.reserve(order)
    if desk.status(order) == .approved {
      sent.append(Sent(order: order, at: clock.now))
    }
  }

  /// The market fills an order it was sent, and the worker executes it.
  mutating func fill(_ order: String) {
    let index = sent.firstIndex { out in out.order == order }
    guard let index else { return }
    sent.remove(at: index)
    filled += Self.quantity
    desk.execute(order)
  }

  /// The market takes as long as it ever has: the slowest fill, for the
  /// order sent first, as every other order still fills in time.
  mutating func fillSlowly(_ order: String) throws {
    try assume(sent.first?.order == order)
    let due = sent[0].at + slowestFill
    if due > clock.now {
      clock.advance(by: due - clock.now)
    }
    fill(order)
  }

  /// A lease passes, while no order is out at the market.
  func aLeasePasses() {
    if sent.isEmpty {
      clock.advance(by: lease)
    }
  }

  /// A release: the desk starts again from the position the market has
  /// filled, and what it held in memory is gone.
  mutating func restart() {
    desk = reopens(Self.start + filled, Self.quantity, Self.limit, clock)
  }

  /// The market never takes the position past the limit.
  var withinTheLimit: Bool {
    Self.start + filled <= Self.limit
  }

  /// The desk counts every fill.
  var countsEveryFill: Bool {
    desk.position == Self.start + filled
  }
  // end snippet

  /// `filled 110, sent [], desk position 110, reserved 0, A done, B done`.
  var description: String {
    let out = sent.map(\.order).joined(separator: ", ")
    return "filled \(Self.start + filled), sent [\(out)], desk \(desk)"
  }
}

/// A desk a release opens as new, with no wait: what the desk before it approved is forgotten.
func asNew(position: Int, quantity: Int, limit: Int, clock: ManualClock) -> ReservationDesk {
  ReservationDesk(start: position, quantity: quantity, limit: limit, clock: clock)
}

// snippet: trading-day-steps
let dayOrders = ["A", "B", "C"]

/// The day's steps, on a desk a release opens as `reopens` does.
func theDay(_ reopens: @escaping Reopens) -> Steps<TradingDay> {
  let orders = elements(dayOrders)
  return steps { TradingDay(reopens) }
    .step("reserve", orders) { day, order in try day.reserve(order) }
    .step("fill", orders) { day, order in day.fill(order) }
    .step("fill slowly", orders) { day, order in try day.fillSlowly(order) }
    .step("a lease passes") { day in day.aLeasePasses() }
    .step("restart") { day in day.restart() }
    .invariant("counts every fill") { day in day.countsEveryFill }
    .invariant("within the limit") { day in day.withinTheLimit }
}

@Test func theDeskKeepsTheLimitThroughTheDay() async {
  await forAll(theDay(ReservationDesk.reopened)).seed(0x5eed).check()
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct TradingDayTests {
  // snippet: trading-day-restarted
  @Test func aDeskRestartedAsNewDoesnt() async {
    await forAll(theDay(asNew)).seed(0x5eed).check()
  }
  // end snippet
}

@Suite struct TradingDayDeskTests {
  @Test func aDeskRestartedAsNewPassesTheLimit() async {
    await withKnownIssue {
      await forAll(theDay(asNew)).seed(0x5eed).check()
    } matching: { issue in
      issue.description.contains(#"invariant "within the limit" broke"#)
    }
  }

  @Test func aLeaseTheSlowestFillOutlastsIsRefused() {
    var desk = shortLeaseDesk(
      ReservationDesk(start: 80, quantity: 15, limit: 100, clock: ManualClock()))
    #expect(throws: ShortLease(lease: .seconds(30))) { try desk.reserve("A") }
    #expect(
      ShortLease(lease: .seconds(30)).description
        == "a lease of 30.0 seconds doesn't outlast the slowest fill, 45.0 seconds")
  }

  @Test func theLeaseOutlastsTheSlowestFill() {
    #expect(lease > slowestFill)
  }

  /// A desk reopened takes no order for a lease, and counts the fills it didn't approve.
  @Test func aReopenedDeskWaitsALeaseAndCountsFillsItDidntApprove() throws {
    let clock = ManualClock()
    var desk = ReservationDesk.reopened(position: 70, quantity: 15, limit: 100, clock: clock)
    try desk.reserve("A")
    #expect(desk.status("A") == .rejected)
    desk.execute("B")
    #expect(desk.position == 85)
    clock.advance(by: lease)
    try desk.reserve("C")
    #expect(desk.status("C") == .approved)
  }

  /// A fill of an order the desk rejected, or already counted, isn't counted again.
  @Test func aFillIsCountedOnce() throws {
    var desk = ReservationDesk(start: 85, quantity: 15, limit: 100, clock: ManualClock())
    try desk.reserve("A")
    try desk.reserve("B")
    desk.execute("A")
    desk.execute("A")
    desk.execute("B")
    #expect(desk.position == 100)
  }
}
