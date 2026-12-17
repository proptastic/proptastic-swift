// How values are drawn: the domains its page shows, and a SKU that doesn't read back.
import Proptastic
import Testing

// snippet: quantities
func quantities() -> some Domain<Int> {
  integers().atLeast(1).atMost(10_000)
}
// end snippet

// snippet: a-nan-bug
func largest(_ numbers: [Double]) -> Double {
  var largest = -Double.infinity
  for number in numbers where number > largest {
    largest = number
  }
  return largest
}
// end snippet

// snippet: mostly-buying
func sidesMostlyBuying() -> some Domain<String> {
  elements("BUY", "BUY", "BUY", "SELL")
}
// end snippet

// snippet: weighted-sides
func sidesWeighted() -> some Domain<String> {
  oneOf(weighted(3, elements("BUY")), elements("SELL"))
}
// end snippet

// snippet: century-edges
func years() -> some Domain<Int> {
  let years = integers().atLeast(1).atMost(3000)
  return years.edges(1600, 1700, 1800, 1900, 2000, 2100)
}
// end snippet

// snippet: near-the-break
func quantitiesNearTheBreak() -> some Domain<Int> {
  oneOf(quantities(), elements(999, 1_000, 1_001))
}
// end snippet

// snippet: sequences
func sequences() -> some Domain<String> {
  strings().from("ACGT").ofLength(atLeast: 1, atMost: 12)
}
// end snippet

/// A stock-keeping unit, `ABC-0042`: its letters, and its number.
struct Sku {
  let letters: Substring
  let number: Int

  /// The SKU `text` writes. Its bug: the number's leading zeros are lost.
  init?(_ text: String) {
    let parts = text.split(separator: "-")
    guard parts.count == 2, let number = Int(parts[1]) else { return nil }
    letters = parts[0]
    self.number = number
  }

  var text: String { "\(letters)-\(number)" }
}

// snippet: skus
func skus() -> some Domain<String> {
  strings().matching("[A-Z]{3}-[0-9]{4}")
}
// end snippet

// snippet: longer-baskets
func longerBaskets() -> some Domain<[Int]> {
  lists(integers().atLeast(1).atMost(99)).averageSize(20)
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct SkuTests {
  // snippet: sku-round-trip
  @Test func aSkuReadsBackAsWritten() async {
    await forAll(skus()).check { sku in
      #expect(Sku(sku)?.text == sku)
    }
  }
  // end snippet
}

@Suite struct DrawingTests {
  /// The domains above draw what their page says they draw.
  @Test func theDomainsDrawWhatThePageSays() async {
    await forAll(
      quantities(), sidesMostlyBuying(), sidesWeighted(), years(),
      quantitiesNearTheBreak()
    ).check { quantity, side, weighted, year, near in
      #expect((1...10_000).contains(quantity) && (1...10_000).contains(near))
      #expect(["BUY", "SELL"].contains(side) && ["BUY", "SELL"].contains(weighted))
      #expect((1...3000).contains(year))
    }
    await forAll(sequences(), longerBaskets()).check { sequence, basket in
      #expect((1...12).contains(sequence.unicodeScalars.count))
      #expect(sequence.allSatisfy { "ACGT".contains($0) })
      #expect(basket.allSatisfy { (1...99).contains($0) })
    }
    #expect(largest([1, .nan, 2]) == 2)
  }
}
