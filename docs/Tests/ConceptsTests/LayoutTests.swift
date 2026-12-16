// Failure output: a counterexample too long for its line, and a name shown safely.
import Proptastic
import Testing

/// The right-to-left override, which would reorder what follows it.
let rightToLeft: Character = "\u{202E}"

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct LayoutTests {
  // snippet: a-long-order
  @Test func aLongOrderStaysUnderAMillion() async {
    await forAll(lists(bigPrices()).ofSize(atLeast: 10)).check { prices in
      let total = prices.reduce(0, +)
      #expect(total < 1_000_000)
    }
  }

  func bigPrices() -> some Domain<Int> {
    integers().atLeast(50_000).atMost(999_999)
  }
  // end snippet

  // snippet: a-name-shown-safely
  @Test func aNameHasNoControlCharacters() async {
    let names = strings().from("ab\(rightToLeft)")
    await forAll(names).check { name in #expect(!name.contains(rightToLeft)) }
  }
  // end snippet
}
