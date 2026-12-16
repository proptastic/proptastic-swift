// Reading a failure: a pin that fails, and a type with no source form, pinned by its seed.
import Proptastic
import Testing

func sortBySet(_ xs: [Int]) -> [Int] {
  Set(xs).sorted()
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct ReadingTests {
  // snippet: a-pin-that-fails
  @Test func sortBySetKeepsSize() async {
    await forAll(lists(integers()))
      .example([0, 0])
      .check { xs in #expect(sortBySet(xs).count == xs.count) }
  }
  // end snippet

  // snippet: a-basket-property
  @Test func aBasketCostsUnderAThousand() async {
    let prices = integers().atLeast(0).atMost(500)
    await forAll(lists(prices).map(Basket.init)).check { basket in
      #expect(basket.total < 1_000)
    }
  }
  // end snippet
}

// snippet: a-basket-class
/// A class of the page's own, which proptastic can't write as Swift.
final class Basket: CustomStringConvertible {
  let prices: [Int]

  init(_ prices: [Int]) { self.prices = prices }

  var total: Int { prices.reduce(0, +) }

  var description: String { "Basket \(prices)" }
}
// end snippet
