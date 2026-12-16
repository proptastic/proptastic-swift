// The pattern pages: each property finding its page's bug.
import Testing

@Suite struct PatternsPagesTests {
  @Test func theFailuresAreThePatterns() throws {
    let failing = { (name: String, test: String) in
      Failing(name: name, test: "PatternsTests.PatternsTests/\(test)", seed: "0x5eed")
    }
    try failures(
      "patterns",
      [
        failing("round-trip", "parsingUndoesFormatting()"),
        failing("time-round-trip", "aTimeReadsBackAsItWasWritten()"),
        failing("date-round-trip", "aDateReadsBackAsItWasWritten()"),
        failing("order-laws", "byPriorityIsAnOrder()"),
        // Swift seeds its hashing afresh in each process, and the law's message gives the two
        // hashes, so the capture's run hashes with the fixed seed Swift's own variable asks for.
        Failing(
          name: "equality-laws",
          test: "PatternsTests.PatternsTests/identifiersAreEqualAsTheyHash()",
          seed: "0x5eed", under: ["SWIFT_DETERMINISTIC_HASHING": "1"]),
        failing("idempotence", "tidyingTwiceIsTidyingOnce()"),
        failing("invariant", "aPlaylistNeverHoldsMoreThanFiveSongs()"),
        failing("commutativity", "combiningBasketsInEitherOrderAgrees()"),
        failing("conservation", "splittingABillKeepsEveryCent()"),
        failing("reference", "binarySearchAgreesWithAScan()"),
        failing("metamorphic", "aHeavierParcelNeverCostsLess()"),
      ])
  }
}
