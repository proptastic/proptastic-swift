// The quickstart's test file, as a reader's package has it: a test of one example, and a property
// beside it that fails, as the page shows. The failing suite runs only where its capture is taken
// (`DocsTests`), so `swift test` here passes.
import Foundation
// snippet: quickstart-test
import Proptastic
import Sort
import Testing

// end snippet
@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the quickstart shows its failure"))
// snippet: quickstart-property
struct SortTests {
  @Test func sortsThreeNumbers() {
    #expect(sort([3, 1, 2]) == [1, 2, 3])
  }

  @Test func sortKeepsSize() async {
    let ints = lists(integers(Int.self))
    await forAll(ints).check { xs in #expect(sort(xs).count == xs.count) }
  }
}
// end snippet

/// Step 4: the counterexample pinned, so the property fails on it before drawing anything.
@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the quickstart shows its failure"))
struct SortPinnedTests {
  // snippet: quickstart-pinned
  @Test func sortKeepsSize() async {
    let ints = lists(integers(Int.self))
    await forAll(ints)
      .example([0, 0])  // the input proptastic found
      .check { xs in #expect(sort(xs).count == xs.count) }
  }
  // end snippet
}

/// Whether the properties that fail on purpose run: only in the child process their capture is
/// taken in.
let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
