// The domains guide: numbers, strings, collections, map and filter, assume, structs and enums.
import Foundation
import Proptastic
import Testing

// snippet: quantities-and-prices
func quantities() -> some Domain<Int32> {
  integers(Int32.self).atLeast(1).atMost(10_000)
}

func pricesInCents() -> some Domain<Int32> {
  integers(Int32.self).greaterThan(0).lessThan(1_000_000)
}
// end snippet

// snippet: symbols-and-sides
func symbols() -> some Domain<String> {
  elements("AAPL", "MSFT", "NVDA")
}

func sides() -> some Domain<Side> {
  any(Side.self)
}
// end snippet

// snippet: notes
func notes() -> some Domain<String> {
  strings().ofLength(atMost: 20)
}
// end snippet

// snippet: alphabets
func tickers() -> some Domain<String> {
  strings().from(.uppercase).ofLength(atLeast: 1, atMost: 5)
}

func orderIDs() -> some Domain<String> {
  strings().from(.uppercase, .digits).ofLength(12)
}
// end snippet

// snippet: non-blank
func accountNames() -> some Domain<String> {
  strings().nonBlank().singleLine().ofLength(atMost: 40)
}
// end snippet

// snippet: collections
func baskets() -> some Domain<[String]> {
  lists(symbols()).ofSize(atLeast: 1, atMost: 5)
}

func watchlists() -> some Domain<Set<String>> {
  sets(symbols())
}

func holdings() -> some Domain<[String: Int32]> {
  maps(symbols(), quantities())
}
// end snippet

// snippet: round-lots
func roundLots() -> some Domain<Int32> {
  integers(Int32.self).atLeast(1).atMost(100).map { lots in lots * 100 }
}

func roundLotsByFilter() -> some Domain<Int32> {
  quantities().filter { quantity in quantity % 100 == 0 }
}
// end snippet

// snippet: excluding-zero
func divisors() -> some Domain<Int32> {
  integers(Int32.self).atLeast(-1_000).atMost(1_000).excluding(0)
}

@Test func dividingThenMultiplyingGivesTheNumberBack() async {
  // Int32.min / -1 overflows, as proptastic found: leave it out
  let numbers = integers(Int32.self).greaterThan(.min)
  await forAll(numbers, divisors()).check { number, divisor in
    let back = number / divisor * divisor + number % divisor
    #expect(back == number)
  }
}
// end snippet

/// `value` brought into `low...high`.
func clamp(_ value: Int32, _ low: Int32, _ high: Int32) -> Int32 {
  min(max(value, low), high)
}

// snippet: trades
func trades() -> some Domain<Trade> {
  domain(symbols(), sides(), quantities(), pricesInCents(), into: Trade.init)
}
// end snippet

// snippet: trades-by-name
func tradesByName() -> some Domain<Trade> {
  domain { source in
    Trade(
      symbol: source.draw(symbols()),
      side: source.draw(sides()),
      quantity: source.draw(quantities()),
      priceInCents: source.draw(pricesInCents()))
  }
}
// end snippet

// snippet: any-trades
func anyTrades() -> some Domain<Trade> {
  any(Trade.self)
    .with(\Trade.symbol, symbols())
    .with(\Trade.quantity, quantities())
    .with(\Trade.priceInCents, pricesInCents())
}
// end snippet

// snippet: orders
func orders() -> some Domain<Order> {
  oneOf(marketOrders(), limitOrders())
}

func marketOrders() -> some Domain<Order> {
  domain(symbols(), quantities(), into: Order.market)
}

func limitOrders() -> some Domain<Order> {
  domain(symbols(), quantities(), pricesInCents(), into: Order.limit)
}
// end snippet

@Suite struct DomainsTests {
  // snippet: two-lots
  @Test func aQuantitySplitsIntoTwoLots() async {
    await forAll(quantities()).check { quantity in
      let firstLot = quantity / 2
      let secondLot = quantity - firstLot

      #expect(firstLot + secondLot == quantity)
    }
  }
  // end snippet

  // snippet: names-are-never-blank
  @Test func anAccountNameTrimsToSomething() async {
    await forAll(accountNames()).check { name in
      #expect(!name.allSatisfy { character in character.isWhitespace })
    }
  }
  // end snippet

  // snippet: round-lot-property
  @Test func aRoundLotIsAWholeNumberOfHundreds() async {
    await forAll(roundLots()).check { quantity in #expect(quantity % 100 == 0) }
  }
  // end snippet

  // snippet: assume-a-range
  @Test func clampingKeepsAValueInItsRange() async {
    let numbers = integers(Int32.self)
    await forAll(numbers, numbers, numbers).check { value, low, high in
      try assume(low <= high)
      let clamped = clamp(value, low, high)
      #expect(low <= clamped && clamped <= high)
    }
  }
  // end snippet

  // snippet: order-property
  @Test func anOrderNamesItsSymbol() async {
    await forAll(orders()).check { order in
      #expect(order.described.contains(order.symbol))
    }
  }
  // end snippet

  // snippet: any-order
  @Test func anyOrderNamesItsSymbol() async {
    await forAll(any(Order.self)).check { order in
      // Foundation finds no empty string in another: an empty symbol is named too
      #expect(order.symbol.isEmpty || order.described.contains(order.symbol))
    }
  }
  // end snippet

  /// The domains the page shows but doesn't check draw what it says they draw.
  @Test func theDomainsDrawWhatThePageSays() async {
    let strings = forAll(notes(), tickers(), orderIDs(), baskets()).tries(50)
    await strings.check { note, ticker, id, basket in
      #expect(note.unicodeScalars.count <= 20)
      #expect((1...5).contains(ticker.count) && ticker.allSatisfy(\.isUppercase))
      #expect(id.count == 12 && (1...5).contains(basket.count))
    }
    let collections = forAll(watchlists(), holdings(), tradesByName(), anyTrades()).tries(50)
    await collections.check { watchlist, holding, byName, byType in
      #expect(watchlist.count <= 3 && holding.count <= 3)
      #expect(byName.quantity >= 1 && byName.priceInCents > 0)
      #expect(byType.quantity >= 1 && byType.priceInCents > 0)
      #expect(["AAPL", "MSFT", "NVDA"].contains(byType.symbol))
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct DomainsFailingTests {
  // snippet: trade-value
  @Test func aTradesValueIsItsQuantityTimesItsPrice() async {
    await forAll(trades()).check { trade in
      let expected = Int(trade.quantity) * Int(trade.priceInCents)

      #expect(Int(trade.valueInCents) == expected)
    }
  }
  // end snippet

  // snippet: assume-too-much
  @Test func clampingIntoOneValueGivesThatValue() async {
    let numbers = integers(Int32.self)
    await forAll(numbers, numbers, numbers).check { value, low, high in
      try assume(low == high)
      #expect(clamp(value, low, high) == low)
    }
  }
  // end snippet
}

/// Whether the properties that fail on purpose run: only in the child process their capture is
/// taken in.
let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
