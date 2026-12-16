// A range goes where a domain goes: the same draws as its named bounds.
import Proptastic
import Testing

@Suite struct RangesTests {
  // snippet: ranges-as-bounds
  @Test func aQuantityAndAPriceAreInRange() async {
    await forAll(1...10_000, 1..<1_000_000).check { quantity, price in
      #expect((1...10_000).contains(quantity))
      #expect((1..<1_000_000).contains(price))
    }
  }
  // end snippet

  // snippet: ranges-as-sizes
  @Test func aBasketHoldsOneToFivePrices() async {
    await forAll(lists(1...99).ofSize(1...5)).check { basket in
      #expect((1...5).contains(basket.count))
    }
  }
  // end snippet

  @Test func aRangeDrawsWhatItsBoundsDraw() async {
    let ranged = await drawn(1...10_000)
    let named = await drawn(integers().atLeast(1).atMost(10_000))
    #expect(ranged == named)
    let halfOpen = await drawn(1..<1_000_000)
    let bounded = await drawn(integers().atLeast(1).lessThan(1_000_000))
    #expect(halfOpen == bounded)
  }

  /// What `domain` draws in 500 tries from one seed, in order.
  func drawn(_ domain: some IntoDomain<Int>) async -> [Int] {
    let seen = Drawn()
    await forAll(domain).seed(0x5eed).tries(500).check { value in seen.add(value) }
    return seen.values
  }
}

/// The values a property's tries were handed, in order.
final class Drawn: @unchecked Sendable {
  private(set) var values: [Int] = []

  func add(_ value: Int) { values.append(value) }
}
