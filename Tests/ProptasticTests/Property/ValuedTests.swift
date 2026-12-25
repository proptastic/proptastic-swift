import Testing

@testable import Proptastic

/// An expression as Swift Testing 6.4 encodes one, for a test on any Swift.
private struct Encoded: Encodable {
  enum CodingKeys: String, CodingKey {
    case kind, runtimeValue
    case parts = "_subexpressions"
  }

  var kind: [String: [String: String]]
  var runtimeValue: [String: String]?
  var parts: [Encoded]

  init(_ code: String, _ value: String? = nil, _ parts: [Encoded] = []) {
    kind = ["generic": ["_0": code]]
    runtimeValue = value.map { ["description": $0] }
    self.parts = parts
  }
}

/// An expectation of an expression that's `Expression`, whatever its form.
private struct Failing<Expression: Encodable> { var evaluatedExpression: Expression }

/// An expression whose value is words, not a value's description.
private struct WordsForAValue: Encodable {
  enum CodingKeys: String, CodingKey {
    case kind, runtimeValue
    case parts = "_subexpressions"
  }

  var kind = ["generic": ["_0": "a"]]
  var runtimeValue = "1"
  var parts: [String] = []
}

/// An expression that says nothing of its parts.
private struct NoParts: Encodable { var kind = ["generic": ["_0": "a"]] }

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

  /// An expectation as Swift Testing 6.4 stores one.
  private struct Failed {
    var isPassing = false
    var evaluatedExpression: Encoded
  }

  /// What a failed expectation of `expression` says, where Swift Testing says `adding` after it.
  private func said(_ expression: Encoded, adding: String = "") -> String {
    let plain = "Expectation failed: " + (expression.kind["generic"]?["_0"] ?? "") + adding
    return Valued.said(plain, of: Failed(evaluatedExpression: expression))
      .replacing("Expectation failed: ", with: "")
  }

  @Test func eachPartsValueFollowsItsCode() {
    let paid = Encoded("paid", "5")
    #expect(said(Encoded("paid == 6", "false", [paid, Encoded("6", "6")])) == "(paid → 5) == 6")
    let twice = Encoded("paid + paid", "10")
    #expect(
      said(Encoded("paid + paid == paid", "false", [twice, paid]))
        == "(paid + paid → 10) == (paid → 5)")
    #expect(said(Encoded("paid == 6", "false", [paid]), adding: ": why") == "(paid → 5) == 6: why")
  }

  @Test func anArgumentStandsAsItIs() {
    let (basket, limit) = (Encoded("basket", "[1]"), Encoded("limit", "2"))
    let call = Encoded("free(basket, over: limit)", "false", [basket, limit])
    #expect(said(call) == "free(basket → [1], over: limit → 2)")
    let plain = Encoded("free(basket, limit)", "false", [basket, limit])
    #expect(said(plain) == "free(basket → [1], limit → 2)")
    let contains = Encoded("basket.contains(limit)", "false", [basket, limit])
    #expect(said(contains) == "(basket → [1]).contains(limit → 2)")
  }

  @Test func aPropertyStandsAsItIsAndWhatIsNegatedHasItsOwnValue() {
    let fee = Encoded("fee", "0.00")
    let zero = Encoded("fee.isZero", "true", [fee, Encoded("isZero", "true")])
    #expect(said(zero) == "(fee → 0.00).isZero → true")
    let free = Encoded("free(fee)", "true", [fee])
    #expect(said(Encoded("!free(fee)", "false", [free])) == "!(free(fee → 0.00) → true)")
  }

  /// Only a whole argument stands without parentheses: not an operand beside a bracket or a comma.
  @Test func anOperandInBracketsIsInItsOwn() {
    let (low, high) = (Encoded("a", "1"), Encoded("b", "2"))
    #expect(said(Encoded("(a < b)", "false", [low, high])) == "((a → 1) < (b → 2))")
    #expect(said(Encoded("f(x, a < b)", "false", [low, high])) == "f(x, (a → 1) < (b → 2))")
  }

  @Test func aPartWithNoValueOrNoPlaceIsLeft() {
    let parts = [Encoded("a"), Encoded("gone", "1"), Encoded("b", "()")]
    #expect(said(Encoded("a == b", "false", parts)) == "a == b")
  }

  @Test func aKindOfExpressionThatIsntKnownIsLeft() {
    var other = Encoded("", "1")
    other.kind = ["other": ["_0": "a"]]
    #expect(said(Encoded("a == b", "false", [other, Encoded("b", "2")])) == "a == (b → 2)")
    #expect(
      Valued.said("Expectation failed: a", of: Failed(evaluatedExpression: other))
        == "Expectation failed: a")
  }

  /// Each part of the form Swift Testing could change: the whole, a value, and the parts.
  @Test func aPartOfTheFormThatIsntKnownLeavesWhatSwiftTestingSays() {
    let plain = "Expectation failed: a"
    #expect(Valued.said(plain, of: Failing(evaluatedExpression: ["a"])) == plain)
    #expect(Valued.said(plain, of: Failing(evaluatedExpression: WordsForAValue())) == plain)
    #expect(Valued.said(plain, of: Failing(evaluatedExpression: NoParts())) == plain)
  }

  @Test func aFormThatIsntKnownLeavesWhatSwiftTestingSays() {
    struct Other: Encodable { var code = "a" }
    struct Holding { var evaluatedExpression = Other() }
    struct Without { var expression = Encoded("a", "1") }
    #expect(Valued.said("a failed", of: Holding()) == "a failed")
    #expect(Valued.said("a failed", of: Without()) == "a failed")
    let part = Encoded("a == b", "false", [Encoded("a", "1")])
    #expect(
      Valued.said("an error was thrown", of: Failed(evaluatedExpression: part))
        == "an error was thrown")
  }
}
