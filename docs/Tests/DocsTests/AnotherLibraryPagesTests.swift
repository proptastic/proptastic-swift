// The domains guide's "A type from another library": a settlement that lands on a Sunday,
// and a fee that rounds to nothing.
import Testing

@Suite struct AnotherLibraryPagesTests {
  @Test func theFailuresAreTheAnotherLibraryPages() throws {
    try failures(
      "another-library",
      [
        Failing(
          name: "settles",
          test: "AnotherLibraryTests.AnotherLibraryFailingTests/aTradeSettlesOnAWeekday()",
          seed: "0x5eed"),
        Failing(
          name: "fee", test: "AnotherLibraryTests.AnotherLibraryFailingTests/aFeeIsNeverZero()",
          seed: "0x5eed"),
      ])
  }
}
