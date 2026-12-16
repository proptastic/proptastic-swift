// "From design to code", its walkthrough: the desk's decision follows the Lean model of it, the
// program Lake builds in models/lean, and a desk off by one at the limit doesn't. Its page's test
// runs them where Lake has built the model.
import Proptastic
import Reservation
import Testing

// snippet: walkthrough-reservation
/// An order of `quantity` at a desk holding `position` and `reserved`.
struct Reservation: Encodable {
  let position: Int
  let reserved: Int
  let quantity: Int
  let limit: Int

  /// What the order is checked beside: the position and every reservation.
  var held: Int { position + reserved }
}
// end snippet

// snippet: walkthrough-follows-lean
/// The Lean model of the desk's decision, the program `lake build`
/// built in models/lean.
func trading() -> Model {
  lean("Trading")
}

/// Reservations whose limit is drawn beside what they'd hold, so an
/// order that exactly fills it comes up often: drawn apart, four numbers
/// seldom meet there.
func reservations() -> some Domain<Reservation> {
  domain { source in
    let position = source.draw(integers().atLeast(0).atMost(200))
    let reserved = source.draw(integers().atLeast(0).atMost(100))
    let quantity = source.draw(integers().atLeast(1).atMost(100))
    let slack = source.draw(integers().atLeast(-3).atMost(3))
    let limit = max(0, position + reserved + quantity + slack)
    return Reservation(
      position: position, reserved: reserved, quantity: quantity, limit: limit)
  }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct WalkthroughPassesTests {
  // snippet: walkthrough-follows-test
  @Test func theDeskFollowsTheModel() async {
    let answer = approvedBy(standing)
    await forAll(reservations()).follows(trading(), answer)
  }
  // end snippet
}

// snippet: walkthrough-approved-by
/// How a test opens a desk: its constructor.
typealias StandingDesks = (Int, Int, Int) -> ReservationDesk

/// The code's answer for an order: whether a desk, the design's or one
/// with a bug, approves it.
func approvedBy(
  _ desks: @escaping StandingDesks
) -> (Reservation) -> Bool {
  { order in
    let desk = desks(order.position, order.quantity, order.limit)
    return desk.canExecute(held: order.held, amount: order.quantity)
  }
}

/// The design's desk, on a clock of its own that never moves.
func standing(start: Int, quantity: Int, limit: Int) -> ReservationDesk {
  ReservationDesk(start: start, quantity: quantity, limit: limit)
}
// end snippet

// snippet: walkthrough-off-by-one-check
/// A desk off by one at the limit, opened as the design's is.
func offByOne(start: Int, quantity: Int, limit: Int) -> ReservationDesk {
  offByOneDesk(standing(start: start, quantity: quantity, limit: limit))
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct WalkthroughTests {
  // snippet: walkthrough-off-by-one-test
  @Test func anOffByOneDeskDoesnt() async {
    await forAll(reservations()).follows(trading(), approvedBy(offByOne))
  }
  // end snippet
}
