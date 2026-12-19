// "Follow a model" and the design guides: the reservation desk follows spec Reserve, on a trading
// floor whose steps are the spec's actions, and a desk with a race doesn't.
import Proptastic
import ProptasticMacros
import Reservation
import Testing

// snippet: spec-actions
/// Spec Reserve's actions, as the test takes them: each method is one,
/// named for it, on an order.
@StepBuilder
protocol Reserve {
  mutating func reserve(_ order: String) throws
  mutating func execute(_ order: String)
  mutating func crash(_ order: String)
  mutating func expire(_ order: String)
}
// end snippet

/// How a test opens a desk on the floor's clock.
typealias Desks = (ManualClock) -> ReservationDesk

/// The desk and the world around it: the workers placing orders, the ones that die, and the
/// clock. A stateful test's steps are what this world does, so the desk needs no method for a
/// crash.
struct TradingFloor: CustomStringConvertible {
  let clock: ManualClock
  var desk: ReservationDesk
  var abandoned: Set<String> = []
  var placed: Set<String> = []

  /// A floor around the desk `desks` opens on this floor's clock.
  init(_ desks: Desks) {
    let clock = ManualClock()
    (self.clock, desk) = (clock, desks(clock))
  }

  /// An order's status as the spec sees it: an approved order whose worker died is crashed,
  /// which the desk can't know.
  func status(_ order: String) -> String {
    let status = desk.status(order)
    return abandoned.contains(order) && status == .approved ? "crashed" : status.rawValue
  }

  /// `position 80, reserved 15, A approved`, and the orders whose worker died.
  var description: String {
    let dead = abandoned.sorted().joined(separator: " ")
    return abandoned.isEmpty ? desk.description : "\(desk), abandoned \(dead)"
  }
}

// snippet: trading-floor
extension TradingFloor: Reserve {
  /// A worker places an order: the desk reserves it, or rejects it.
  mutating func reserve(_ order: String) throws {
    try desk.reserve(order)
    placed.insert(order)
  }

  /// The worker executes the order it placed.
  mutating func execute(_ order: String) {
    if placed.contains(order) && !abandoned.contains(order) {
      desk.execute(order)
    }
  }

  /// The worker holding an approved order dies: nothing calls the desk
  /// for that order again.
  mutating func crash(_ order: String) {
    if desk.status(order) == .approved {
      abandoned.insert(order)
    }
  }

  /// Time passes until a dead worker's lease has run out.
  mutating func expire(_ order: String) {
    if abandoned.contains(order) && desk.status(order) == .approved {
      clock.advance(by: lease)
    }
  }

  /// Whether time can pass: only while no live worker holds a lease.
  /// A live worker executes in time, as the spec assumes, and one clock
  /// moving on would expire its lease too.
  var noLiveLease: Bool {
    !placed.contains { order in status(order) == "approved" }
  }
}
// end snippet

// snippet: spec-trading
let orders = ["A", "B", "C"]

/// The floor's state, named as the spec names it.
struct Named: Encodable {
  let position: Int
  let reserved: Int
  let status: [String: String]
}

/// Spec Reserve, as TLC checked it with three orders.
func reserveSpec() -> Spec<TradingFloor> {
  spec("Reserve", variables: named, within: { _ in true })
}

/// The floor's state, as the spec names it.
func named(_ floor: TradingFloor) -> Named {
  Named(
    position: floor.desk.position, reserved: floor.desk.reserved,
    status: Dictionary(
      uniqueKeysWithValues: orders.map { order in (order, floor.status(order)) }
    ))
}

/// What the world does to a desk: the spec's actions, on any order.
func theDesk(_ desks: @escaping Desks) -> ReserveSteps<TradingFloor> {
  ReserveSteps.steps { TradingFloor(desks) }
    .reserve(elements(orders))
    .execute(elements(orders))
    .crash(elements(orders))
    .expire(elements(orders))
    .when { floor in floor.noLiveLease }
}
// end snippet

/// The design's desk: 80 held, orders of 15, a limit of 100.
func theDesign(_ clock: ManualClock) -> ReservationDesk {
  ReservationDesk(start: 80, quantity: 15, limit: 100, clock: clock)
}

/// A desk with the race planted.
func racing(_ clock: ManualClock) -> ReservationDesk {
  raceDesk(ReservationDesk(start: 80, quantity: 15, limit: 100, clock: clock))
}

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct ReservePassesTests {
  // snippet: spec-follows
  @Test func theDeskFollowsTheSpec() async {
    let steps = theDesk(theDesign)
    await forAll(steps).seed(0x5eed).follows(reserveSpec())
  }
  // end snippet

  // snippet: keep-the-fix
  @Test func theFixKeepsTheRaceOut() async {
    await forAll(theDesk(theDesign))
      // the race, pinned
      .example(ReserveStep.reserve("A"), ReserveStep.reserve("B"))
      .seed(0x5eed)
      .follows(reserveSpec())
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct ReserveTests {
  // snippet: spec-race
  @Test func aCheckThenExecuteDeskDoesnt() async {
    await forAll(theDesk(racing)).follows(reserveSpec())
  }
  // end snippet
}
