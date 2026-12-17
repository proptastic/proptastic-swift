// From example tests: a parameterized test of a price's format, the property it becomes, and
// the cases both share.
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

/// The fixed format the shared cases run against: the cents padded to two digits.
private func format(_ cents: Int) -> String {
  let fraction = cents % 100
  return "\(cents / 100)." + (fraction < 10 ? "0" : "") + "\(fraction)"
}

// snippet: money-shared
let amounts = [150, 1_099, 99]

@Test(arguments: amounts)
func showsTwoDecimals(cents: Int) {
  let shown = format(cents)
  #expect(shown.split(separator: ".").last?.count == 2, "\(shown)")
}

@Test func anyAmountReadsBack() async {
  await forAll(integers().atLeast(0).atMost(1_000_000))
    .examples(amounts)
    .check { cents in #expect(Money.parse(format(cents)) == cents) }
}
// end snippet
