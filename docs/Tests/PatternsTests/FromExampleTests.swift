// From example tests: a parameterized test of a price's format, and the property it becomes.
import Patterns
import Proptastic
import Testing

// snippet: money-examples
@Test(arguments: [(150, "1.50"), (1_099, "10.99"), (99, "0.99")])
func formatsAPrice(cents: Int, shown: String) {
  #expect(Money.format(cents) == shown)
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct FromExampleTests {
  // snippet: money-property
  @Test func aPriceReadsBackAsItsCents() async {
    await forAll(integers().atLeast(0).atMost(1_000_000))
      .example(150)
      .example(1_099)
      .example(99)
      .check { cents in #expect(Money.parse(Money.format(cents)) == cents) }
  }
  // end snippet
}
