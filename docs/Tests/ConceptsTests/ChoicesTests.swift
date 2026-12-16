// Domains and choices: a wrong property over digits, and the choices its failure saves.
import Proptastic
import Testing

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct ChoicesTests {
  // snippet: choices-digits
  @Test func digitsAddUpToUnderTen() async {
    let digits = lists(integers().atLeast(0).atMost(9))
    await forAll(digits).check { digits in
      #expect(digits.reduce(0, +) < 10)
    }
  }
  // end snippet
}
