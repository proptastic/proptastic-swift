// "From code to design": the inherited desk's tests, which pass, the spec backed out of it, which
// it follows, and the design, which it doesn't.
import Inherited
import Proptastic
import Testing

// snippet: inherited-tests
@Suite struct InheritedDeskTests {
  @Test func anOrderThatFitsIsExecuted() {
    var desk = TradingDesk(start: 80, quantity: 15, limit: 100)
    desk.check("A")
    desk.execute("A")
    #expect(desk.position == 95)
    #expect(desk.fills == ["A"])
  }

  @Test func anOrderPastTheLimitIsRejected() {
    var desk = TradingDesk(start: 90, quantity: 15, limit: 100)
    desk.check("A")
    #expect(desk.status("A") == .rejected)
  }

  @Test func theSecondOrderSeesTheFirst() {
    var desk = TradingDesk(start: 80, quantity: 15, limit: 100)
    desk.check("A")
    desk.execute("A")
    desk.check("B")
    #expect(desk.status("B") == .rejected)
  }
}
// end snippet

/// Each order's status, as the spec spells it: `A :> "approved"`.
private func statuses(_ desk: TradingDesk) -> [String: String] {
  Dictionary(uniqueKeysWithValues: orders.map { order in (order, desk.status(order).rawValue) })
}

/// The inherited desk's state, as spec CheckThenExecute names it.
struct Checked: Encodable {
  let position: Int
  let status: [String: String]
}

// snippet: inherited-follows
/// The spec backed out of the desk: what the code does, not what it should.
func checkThenExecute() -> Spec<TradingDesk> {
  spec("CheckThenExecute", variables: checked, within: { _ in true })
}

/// The desk's state, as the spec names it.
func checked(_ desk: TradingDesk) -> Checked {
  Checked(position: desk.position, status: statuses(desk))
}

/// The desk's steps, named as the spec names them, on any of three orders.
func theInheritedDesk() -> Steps<TradingDesk> {
  steps { TradingDesk(start: 80, quantity: 15, limit: 100) }
    .step("check", elements(orders)) { desk, order in desk.check(order) }
    .step("execute", elements(orders)) { desk, order in desk.execute(order) }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct InheritedPassesTests {
  // snippet: inherited-follows-test
  @Test func theDeskFollowsTheSpecBackedOutOfIt() async {
    await forAll(theInheritedDesk()).follows(checkThenExecute())
  }
  // end snippet
}

// snippet: inherited-reserve
/// What spec Reserve calls reserved: 15 for each approved order not yet
/// executed. The inherited desk keeps no such number, but it holds the
/// capacity all the same.
func reserved(_ desk: TradingDesk) -> Int {
  15 * orders.filter { order in desk.status(order) == .approved }.count
}

/// Spec Reserve, the intended design, with the inherited desk's state.
func theDesignsSpec() -> Spec<TradingDesk> {
  spec("Reserve", variables: asReserved, within: { _ in true })
}

/// The desk's state, as spec Reserve names it.
func asReserved(_ desk: TradingDesk) -> Named {
  Named(
    position: desk.position, reserved: reserved(desk),
    status: statuses(desk))
}

/// The inherited desk's check is where the design reserves.
func asTheDesignNamesIt() -> Steps<TradingDesk> {
  steps { TradingDesk(start: 80, quantity: 15, limit: 100) }
    .step("reserve", elements(orders)) { desk, order in desk.check(order) }
    .step("execute", elements(orders)) { desk, order in desk.execute(order) }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct InheritedTests {
  // snippet: inherited-reserve-test
  @Test func theInheritedDeskDoesntFollowTheDesign() async {
    await forAll(asTheDesignNamesIt()).follows(theDesignsSpec())
  }
  // end snippet
}
