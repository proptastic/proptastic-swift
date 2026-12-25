// Targeted tries: the basket the climb found, past free delivery's promise.
import Testing

@Suite struct TargetedPagesTests {
  @Test func theFailureIsThePages() throws {
    try failures(
      "targeted",
      [
        Failing(
          name: "totals", test: "ConceptsTests.TargetedTests/deliveryIsFreeForEveryBasket()",
          seed: "0xf", olderSwift: true)
      ])
  }
}
