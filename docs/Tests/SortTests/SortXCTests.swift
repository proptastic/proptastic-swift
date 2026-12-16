// The quickstart's property under XCTest, as With your test framework shows it: a class that
// inherits `PropertyTestCase`, so an `XCTAssert…` inside `check` fails the try. It runs only where
// its capture is taken (`DocsTests`), so `swift test` here passes.
// snippet: xctest-head
import Proptastic
import Sort
import XCTest

final class SortXCTests: PropertyTestCase {
  // end snippet
  override func setUpWithError() throws {
    try XCTSkipUnless(failingOnPurpose, "fails on purpose: the page shows its failure")
  }

  // snippet: xctest-property
  func testSortsThreeNumbers() {
    XCTAssertEqual(sort([3, 1, 2]), [1, 2, 3])
  }

  func testSortKeepsSize() async {
    let ints = lists(integers(Int.self))
    await forAll(ints).check { xs in XCTAssertEqual(sort(xs).count, xs.count) }
  }
}
// end snippet
