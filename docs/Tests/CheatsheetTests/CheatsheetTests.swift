// The cheatsheet: a property, its settings, domains, inside the check, and a failure.
import Foundation
import Proptastic
import ProptasticIdentifiers
import ProptasticMacros
import ProptasticSerials
import Testing

func sort(_ xs: [Int]) -> [Int] { xs.sorted() }

/// Sorts through a set, which drops what's repeated.
func bySet(_ xs: [Int]) -> [Int] { Set(xs).sorted() }

struct Trade {
  let code: String
  let quantity: Int64
}

@Arbitrary struct Order {
  let quantity: Int64
  let limit: Int64
}

// snippet: cheatsheet-property
@Test func sortKeepsSize() async {
  await forAll(lists(integers()))  // which inputs
    .check { xs in #expect(sort(xs).count == xs.count) }
}
// end snippet

@Suite struct CheatsheetTests {
  @Test func theSettingsChain() async {
    // snippet: cheatsheet-chain
    await forAll(lists(integers()))
      .example([0, 0])  // runs first, every run
      .tries(1_000)  // random tries after the examples
      .seed(0x5eed)  // the same tries every run
      .check { xs in #expect(sort(xs).count == xs.count) }
    // end snippet
  }

  @Test func twoDraws() async {
    // snippet: cheatsheet-two-draws
    await forAll(integers(), integers())  // two draws, or more
      .example(0, 1)  // a value for each
      .check { one, two in #expect(max(one, two) == max(two, one)) }
    // end snippet
  }

  @Test func boundsBothWays() async {
    // snippet: cheatsheet-bounds
    let named = integers().atLeast(1).atMost(10)
    let ranged = 1...10  // the same draws, as a range
    let sized = lists(1...99).ofSize(1...5)  // sizes too
    // end snippet
    await forAll(named, ranged, sized).check { named, ranged, sized in
      #expect((1...10).contains(named) && (1...10).contains(ranged))
      #expect((1...5).contains(sized.count))
    }
  }

  @Test func theDomainsDrawWhatTheySay() async {
    // snippet: cheatsheet-domains
    let counts = integers(Int64.self).atLeast(1).atMost(1_000)
    let prices = doubles().finite().atLeast(0)
    let codes = strings().ofLength(3).from(.uppercase)
    let sides = elements("buy", "sell")
    let baskets = lists(counts).ofSize(atLeast: 1)
    let tags = sets(codes)
    let stock = maps(codes, counts)
    let notes = optionals(strings())
    let nonZero = integers(Int64.self).excluding(0)
    let evens = integers(Int32.self).map { half in Int64(half) * 2 }
    let small = integers(Int64.self).filter { number in number < 100 }
    let mixed = oneOf(weighted(3, evens), nonZero)
    let trades = domain(codes, counts, into: Trade.init)
    let typed = any(Order.self).with(\Order.quantity, counts)
    let lengths = integers().atLeast(0).atMost(5)
    let picked = lengths.flatMap { size in lists(sides).ofSize(size) }
    // end snippet
    let collections = forAll(prices, baskets, tags, stock, notes, mixed).tries(50)
    await collections.check { price, basket, tag, held, _, _ in
      let codes = tag.union(held.keys)
      #expect(price >= 0 && !basket.isEmpty && codes.allSatisfy { code in code.count == 3 })
    }
    await forAll(trades, typed, picked, small).tries(50).check { trade, typed, picked, small in
      #expect((1...1_000).contains(trade.quantity) && trade.code.count == 3)
      #expect((1...1_000).contains(typed.quantity) && picked.count <= 5 && small < 100)
    }
  }

  @Test func theDatesDrawWhatTheySay() async {
    // snippet: cheatsheet-dates
    let days = dates().atLeast(Date(timeIntervalSinceReferenceDate: 0))
    let weekdays = dates().excluding(.saturday, .sunday)
    let slots = times().every(.seconds(15 * 60))
    let moments = instants()
    let waits = durations().atLeast(.zero)
    let zoned = dateTimes().inZones(zones())
    let cells = dates().inSerials(.excel1900)
    // end snippet
    await forAll(days, weekdays, slots, moments).tries(50).check { day, weekday, slot, _ in
      #expect(day.timeIntervalSinceReferenceDate >= 0)
      var utc = Calendar(identifier: .gregorian)
      utc.timeZone = TimeZone(identifier: "UTC") ?? .current
      #expect(!utc.isDateInWeekend(weekday))
      #expect(Int(slot.timeIntervalSinceReferenceDate) % (15 * 60) == 0)
    }
    await forAll(waits, zoned, cells).tries(50).check { wait, _, cell in
      #expect(wait >= .zero && cell.rounded() == cell)
    }
  }

  @Test func theFormatsDrawWhatTheySay() async {
    // snippet: cheatsheet-formats
    let prices = decimals().places(2).atLeast(0)
    let ids = uuids()
    let cards = luhnNumbers()
    let accounts = ibans()
    let typos = isbns().mistyped()
    let skus = strings().matching("[A-Z]{3}-[0-9]{4}")
    let payloads = bytes().ofSize(atMost: 64)
    let encoded = bytes().inBase64()
    // end snippet
    await forAll(prices, ids, cards, accounts, typos).tries(50).check { price, _, card, _, _ in
      #expect(price >= 0 && !card.isEmpty)
    }
    await forAll(skus, payloads, encoded).tries(50).check { sku, payload, text in
      #expect(sku.count == 8 && payload.count <= 64 && text.count.isMultiple(of: 4))
    }
  }

  @Test func insideTheCheck() async {
    // snippet: cheatsheet-inside
    let numbers = integers().atLeast(-1_000).atMost(1_000)
    await forAll(numbers, numbers).check { num, den in
      try assume(den != 0)  // not a try: draw again
      classify(num == 0, "zero")  // counted
      require(10, num < 0, "negative")  // or fail
      #expect(num / den * den + num % den == num)
    }
    // end snippet
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the cheatsheet shows the failure"))
struct CheatsheetFailingTests {
  // snippet: cheatsheet-failing
  @Test func bySetKeepsSize() async {
    await forAll(lists(integers()))  // sorts through a set
      .check { xs in #expect(bySet(xs).count == xs.count) }
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
