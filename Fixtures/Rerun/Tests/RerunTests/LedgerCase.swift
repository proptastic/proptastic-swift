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

// Only on Apple's platforms: SwiftPM's test discovery on Linux names a nested class without the
// types around it, so a package with one doesn't build there.
#if canImport(ObjectiveC)
  extension LedgerCase {
    /// The property in a class declared inside another, which XCTest on a Mac selects only by its
    /// runtime name, `_TtCC10RerunTests10LedgerCase6Nested`: no `swift test --filter` runs it.
    final class Nested: PropertyTestCase {
      func testHoldsBalance() async {
        await forAll(integers(Int.self)).check { amount in XCTAssertLessThan(amount, 1000) }
      }
    }
  }
#endif
