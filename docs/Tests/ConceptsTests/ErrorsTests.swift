// Errors: what proptastic refuses, other than a counterexample.
import Foundation
import Proptastic
import Testing

/// A list the threads add to, behind a lock of its own.
final class Hands: @unchecked Sendable {
  private let lock = NSLock()
  private var added: [Int] = []

  func add() { lock.withLock { added.append(1) } }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its refusal"))
struct ErrorsTests {
  // snippet: error-bounds
  @Test func aQuantityIsPositive() async {
    let lots = integers().atLeast(10).atMost(1)
    await forAll(lots).check { lot in #expect(lot > 0) }
  }
  // end snippet

  // snippet: error-regex
  @Test func aCodeIsNotAWord() async {
    let codes = strings().matching("(?!word)[a-z]{4}")
    await forAll(codes).check { code in #expect(code != "word") }
  }
  // end snippet

  // snippet: error-allow
  @Test func sortingKeepsTheLength() async {
    await forAll(lists(integers()))
      .allow("size", "long lists are the point")
      .check { xs in #expect(xs.sorted().count == xs.count) }
  }
  // end snippet

  // snippet: error-threads
  @Test func manyHandsOnOneList() async {
    let adds = steps { Hands() }.step("add") { list in list.add() }
    await forAll(adds).threads(16).check()
  }
  // end snippet
}
