// From example tests: the amounts the picked cases missed.
import Testing

@Suite struct FromExamplePagesTests {
  @Test func theFailureIsThePages() throws {
    try failures(
      "from-example-tests",
      [
        Failing(
          name: "money", test: "PatternsTests.FromExampleTests/aPriceReadsBackAsItsCents()",
          seed: "0x5eed")
      ])
  }
}
