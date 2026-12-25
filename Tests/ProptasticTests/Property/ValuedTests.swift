import Testing

@testable import Proptastic

@Suite struct ValuedTests {
  /// What a failed expectation in `body` says.
  private func said(_ body: () throws -> Void) -> String? {
    let seen = Seen()
    try? withKnownIssue {
      try body()
    } matching: { issue in
      seen.add(Valued.said(by: issue.kind))
      return true
    }
    return seen.all.first
  }

  @Test func anOperandsValueIsInParenthesesAndALiteralHasNone() {
    let paid = 5
    let left = said { #expect(paid == 6) }
    #expect(left == "Expectation failed: (paid → 5) == 6")
    let right = said { #expect(7 < paid) }
    #expect(right == "Expectation failed: 7 < (paid → 5)")
    let both = said { #expect(paid + paid == paid) }
    #expect(both == "Expectation failed: (paid + paid → 10) == (paid → 5)")
    let grouped = said { #expect(paid == 1_000) }
    #expect(grouped == "Expectation failed: (paid → 5) == (1_000 → 1000)")
  }

  @Test func aValueThatNeedsNoneIsLeft() {
    let paid = false
    let failed = said { #expect(paid) }
    #expect(failed == "Expectation failed: paid")
  }

  @Test func aTextsValueIsQuoted() {
    let name = "a → b"
    let failed = said { #expect(name == "x") }
    #expect(failed == #"Expectation failed: (name → "a → b") == "x""#)
  }

  @Test func requireSaysItsValuesToo() {
    let paid = 5
    let failed = said { try #require(paid == 6) }
    #expect(failed == "Expectation failed: (paid → 5) == 6")
  }

  @Test func anErrorThrownIsSaidAsItIs() {
    let said = said { #expect(throws: Never.self) { throw CancellationError() } }
    #expect(said?.contains("an error was thrown when none was expected") == true)
  }

  @Test func anArgumentStandsAsItIsAndANegatedCallKeepsItsParts() {
    let basket = Valued(code: "basket", value: "[1]")
    let limit = Valued(code: "limit", value: "2")
    let call = Valued(code: "free(basket, over: limit)", value: "false", parts: [basket, limit])
    #expect(call.said == "free(basket → [1], over: limit → 2)")
    #expect(Valued(code: "!" + call.code, parts: [call]).said == "!" + call.said)
    let contains = Valued(code: "basket.contains(limit)", parts: [basket, limit])
    #expect(contains.said == "(basket → [1]).contains(limit → 2)")
  }

  @Test func aPartWithNoValueOrNoPlaceIsLeft() {
    let parts = [
      Valued(code: "a"), Valued(code: "gone", value: "1"), Valued(code: "b", value: "()"),
    ]
    #expect(Valued(code: "a == b", parts: parts).said == "a == b")
  }
}
