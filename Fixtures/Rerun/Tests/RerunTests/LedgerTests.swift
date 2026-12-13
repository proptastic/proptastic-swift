import Proptastic
import Testing

/// Two properties that fail on any large enough amount, one named as the start of the other's
/// name, so a filter that isn't anchored would run both.
@Suite struct Ledger {
  @Test func keepsBalance() async {
    await forAll(integers(Int.self)).check { amount in #expect(amount < 1000) }
  }

  @Test func keepsBalanceAfterAll() async {
    await forAll(integers(Int.self)).check { amount in #expect(amount < 1000) }
  }
}
