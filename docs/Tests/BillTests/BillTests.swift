// proptastic.io's first example: a bill split that loses a cent. The site pins its snippets and
// what it prints, in a terminal's colours, from `docs/swift.json`, as proptastic's docs do.
import Bill
import Foundation
import Proptastic
import Testing

/// Whether this run is its page's, which shows the failure, so `swift test` here passes.
private let failingOnPurpose =
  ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"

struct BillExampleTests {
  // snippet: bill-example
  @Test func aBillOf1000SplitsBetweenFour() {
    let shares = split(1000, between: 4)
    #expect(shares == [250, 250, 250, 250])
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the site shows its failure"))
struct BillTests {
  // snippet: bill-property
  @Test func splittingABillKeepsEveryCent() async {
    // which inputs: any bill, between any 1 to 12 people
    let bills = 0...100_000
    let people = 1...12
    await forAll(bills, people).check { totalInCents, people in
      // split it, then add up what everyone paid
      let paid = split(totalInCents, between: people).reduce(0, +)
      // the rule: together they paid the whole bill
      #expect(paid == totalInCents)
    }
  }
  // end snippet
}

/// The counterexample pinned, as the failure says to.
@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its pin is the counterexample"))
struct BillPinnedTests {
  @Test func splittingABillKeepsEveryCent() async {
    let bills = 0...100_000
    let people = 1...12
    // snippet: bill-pinned
    await forAll(bills, people)
      .example(1, 2)
      .check { totalInCents, people in
        let paid = split(totalInCents, between: people).reduce(0, +)
        #expect(paid == totalInCents)
      }
    // end snippet
  }
}
