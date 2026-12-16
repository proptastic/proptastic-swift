// "Async code": the shelf's steps awaited one at a time, which pass, then on two threads' tasks,
// which find the take that runs in another's await, and the fix.
import Proptastic
import Stock
import Testing

// snippet: async-steps-state
/// A shelf, and what it should hold: each step checks one against the
/// other.
final class Stocked {
  let shelf = Shelf(holding: 100)
  var expected = 100

  /// Puts `quantity` on the shelf, and counts it.
  func put(_ quantity: Int) async {
    await shelf.put(quantity)
    expected += quantity
    #expect(await shelf.held == expected)
  }

  /// Takes `quantity` if the shelf says it can, and counts it.
  func take(_ quantity: Int) async {
    if await shelf.take(quantity) {
      expected -= quantity
    }
    #expect(await shelf.held == expected)
  }
}
// end snippet

// snippet: async-steps
func aStockedShelf() -> Steps<Stocked> {
  steps { Stocked() }
    .step("put", amounts()) { stocked, quantity in
      await stocked.put(quantity)
    }
    .step("take", amounts()) { stocked, quantity in
      await stocked.take(quantity)
    }
}
// end snippet

// snippet: async-tasks
/// Takes from a shelf that `open` opens, each recording whether it was
/// filled.
func takes<S: Stocking>(_ open: @escaping @Sendable () -> S) -> Steps<S> {
  steps { open() }
    .step("take", amounts()) { shelf, quantity in
      record(await shelf.take(quantity))
    }
}
// end snippet

@Suite struct AsyncStepsTests {
  // snippet: async-steps-check
  @Test func theShelfKeepsCount() async {
    await forAll(aStockedShelf()).check()
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct AsyncTests {
  // snippet: async-tasks-check
  @Test func takesAtOnceKeepTheShelf() async {
    await forAll(takes { Shelf(holding: 100) }).threads(2).check()
  }
  // end snippet

  // snippet: async-tasks-pinned
  @Test func takesAtOnceKeepTheShelfPinned() async {
    await forAll(takes { Shelf(holding: 100) })
      .threads(2)
      .example(thread([step("take", 60)]), thread([step("take", 60)]))
      .tries(0)
      .check()
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct AsyncPassesTests {
  // snippet: async-tasks-fixed
  @Test func theFixKeepsTheShelf() async {
    await forAll(takes { FixedShelf(holding: 100) })
      .threads(2)
      .example(thread([step("take", 60)]), thread([step("take", 60)]))
      .check()
  }
  // end snippet
}
