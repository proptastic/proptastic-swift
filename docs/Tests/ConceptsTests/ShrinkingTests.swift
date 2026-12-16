// The shrinking page: a failure as found and shrunk, everyday characters first, and a failure
// that doesn't come back.
import Foundation
import Proptastic
import Testing

func total(_ prices: [Int]) -> Int {
  prices.reduce(0, +)
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct ShrinkingTests {
  // snippet: a-small-basket
  @Test func aSmallBasketCostsUnderAHundred() async {
    let prices = integers().atLeast(0).atMost(1_000)
    await forAll(lists(prices).ofSize(atMost: 5)).check { prices in
      #expect(total(prices) < 100)
    }
  }
  // end snippet

  // snippet: a-short-name
  @Test func aNameFitsTheField() async {
    await forAll(strings()).check { name in
      #expect(name.count <= 5)
    }
  }
  // end snippet

  // snippet: a-cache-property
  @Test func theCacheAnswersTheListPrice() async {
    let cache = PriceCache()  // one cache for every try, kept between them
    await forAll(integers().atLeast(1).atMost(1_000)).check { sku in
      #expect(cache.price(sku) == listPrice(sku))
    }
  }
  // end snippet
}

/// A cache with a bug: a miss answers 0, and only then loads the price.
final class PriceCache: @unchecked Sendable {
  private var prices: [Int: Int] = [:]
  private let lock = NSLock()

  func price(_ sku: Int) -> Int {
    lock.withLock {
      let known = prices[sku]
      prices[sku] = listPrice(sku)
      return known ?? 0
    }
  }
}

func listPrice(_ sku: Int) -> Int {
  100 + sku % 50
}

/// Whether the properties that fail on purpose run: only in the child process their capture is
/// taken in.
let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
