// How values are drawn: a SKU that doesn't read back.
import Testing

@Suite struct DrawingPagesTests {
  @Test func theFailuresAreTheDrawingPages() throws {
    try failures(
      "drawing",
      [
        Failing(
          name: "sku",
          test: "ConceptsTests.SkuTests/aSkuReadsBackAsWritten()",
          seed: "0x5eed")
      ])
  }
}
