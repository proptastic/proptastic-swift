// How values are drawn: a SKU that doesn't read back, and half the longer baskets asked to hold
// twenty items.
import Testing

@Suite struct DrawingPagesTests {
  @Test func theFailuresAreTheDrawingPages() throws {
    try failures(
      "drawing",
      [
        Failing(
          name: "sku",
          test: "ConceptsTests.SkuTests/aSkuReadsBackAsWritten()",
          seed: "0x5eed"),
        Failing(
          name: "half-the-baskets",
          test: "ConceptsTests.RequireTests/halfTheLongerBasketsHoldTwenty()",
          seed: "0x5eed"),
      ])
  }
}
