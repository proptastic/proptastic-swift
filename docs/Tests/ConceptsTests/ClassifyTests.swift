// Classify and require: how often each case came up, and a run failed, or told incomplete, when a
// case that matters comes up too rarely.
import Proptastic
import Testing

@Suite struct ClassifyTests {
  // snippet: see-the-draws
  @Test func quantitiesReachBothEnds() async {
    await forAll(quantities()).check { quantity in
      classify(quantity == 1, "the least")
      classify(quantity == 10_000, "the most")
      classify(quantity > 1 && quantity < 10_000, "between")
    }
  }
  // end snippet

  // snippet: require-longer-baskets
  @Test func fullBasketsComeUpWhenBasketsAreLonger() async {
    let items = integers().atLeast(1).atMost(99)
    await forAll(lists(items).averageSize(20)).check { basket in
      require(10, basket.count >= 20, "twenty items or more")
      #expect(total(basket) >= basket.count)
    }
  }
  // end snippet

  // snippet: require-an-example
  @Test func aFullBasketIsCheckedEveryRun() async {
    await forAll(lists(integers().atLeast(1).atMost(99)))
      .example(Array(repeating: 99, count: 20))
      .check { basket in #expect(total(basket) >= basket.count) }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct RequireTests {
  // snippet: require-full-baskets
  @Test func fullBasketsComeUp() async {
    await forAll(lists(integers().atLeast(1).atMost(99))).check { basket in
      require(20, basket.count >= 20, "twenty items or more")
      #expect(total(basket) >= basket.count)
    }
  }
  // end snippet

  // snippet: require-eighteen
  @Test func basketsOfEighteenComeUp() async {
    await forAll(lists(integers().atLeast(1).atMost(99))).check { basket in
      require(10, basket.count >= 18, "eighteen items or more")
      #expect(total(basket) >= basket.count)
    }
  }
  // end snippet

  // snippet: half-the-baskets
  @Test func halfTheLongerBasketsHoldTwenty() async {
    let prices = integers().atLeast(1).atMost(99)
    await forAll(lists(prices).averageSize(20)).check { basket in
      require(50, basket.count >= 20, "twenty items or more")
    }
  }
  // end snippet
}
