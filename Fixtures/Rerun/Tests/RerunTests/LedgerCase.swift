import Proptastic
import XCTest

/// The same two properties under XCTest, one method named as the start of the other's name, so a
/// filter that isn't anchored at the end would run both.
final class LedgerCase: PropertyTestCase {
  func testKeepsBalance() async {
    await forAll(integers(Int.self)).check { amount in XCTAssertLessThan(amount, 1000) }
  }

  func testKeepsBalanceAfterAll() async {
    await forAll(integers(Int.self)).check { amount in XCTAssertLessThan(amount, 1000) }
  }
}
