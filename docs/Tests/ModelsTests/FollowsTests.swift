// "Follow a model": the desk checked against a model of its decision.
import Proptastic
import Testing
import Trading

/// The desk's model, the package's `desk-model`, run as a process of its own.
func deskModel() -> Model {
  command(".build/debug/desk-model")
}

// snippet: follows-orders
/// Orders whose limit is drawn near what they'd hold, so one that
/// exactly fills it comes up.
func orders() -> some Domain<Order> {
  let held = integers().atLeast(0).atMost(100)
  let quantity = integers().atLeast(1).atMost(20)
  let slack = integers().atLeast(-2).atMost(2)
  return domain(held, quantity, slack) { held, quantity, slack in
    Order(held: held, quantity: quantity, limit: held + quantity + slack)
  }
}
// end snippet

// snippet: follows-unreachable
/// Orders far below their limit: none can breach it.
func smallOrders() -> some Domain<Order> {
  let held = integers().atLeast(0).atMost(10)
  let quantity = integers().atLeast(1).atMost(10)
  return domain(held, quantity) { held, quantity in
    Order(held: held, quantity: quantity, limit: 1_000)
  }
}

@Suite struct SmallOrdersTests {
  @Test func smallOrdersAllFit() async {
    await forAll(smallOrders())
      .unreachable("breach", "these orders are all far below the limit")
      .follows(deskModel(), approves)
  }
}
// end snippet

@Suite(.enabled(if: shownOnItsPage, "fails on purpose: its page shows the failure"))
struct FollowsTests {
  // snippet: follows-check
  @Test func theDeskFollowsTheModel() async {
    let model = deskModel()
    await forAll(orders()).follows(model, approves)
  }
  // end snippet
}

// snippet: follows-approves
/// What the desk says of an order: the answer the model is asked for.
func approves(_ order: Order) -> Bool {
  canExecute(held: order.held, quantity: order.quantity, limit: order.limit)
}
// end snippet
