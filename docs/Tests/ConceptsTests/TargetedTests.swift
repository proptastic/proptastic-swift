// Targeted tries: `target` climbs toward the baskets that cost the most.
import Proptastic
import Testing

/// Free delivery is a promise for baskets under 15,000 cents, said to hold for every basket.
func deliveredFree(_ basket: [Int]) -> Bool {
  basket.reduce(0, +) < 15_000
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct TargetedTests {
  // snippet: target-totals
  @Test func deliveryIsFreeForEveryBasket() async {
    let baskets = lists(integers().atLeast(0).atMost(1_000))
    await forAll(baskets).check { basket in
      target(total(basket))
      classify(total(basket) >= 10_000, "10,000 cents or more")
      #expect(deliveredFree(basket))
    }
  }
  // end snippet
}
