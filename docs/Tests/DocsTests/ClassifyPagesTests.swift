// Classify and require: a case that comes up too rarely, and one too near its share to tell.
import Testing

@Suite struct ClassifyPagesTests {
  @Test func theRunsAreTheClassifyPage() throws {
    try failures(
      "classify",
      [
        Failing(
          name: "full-baskets", test: "ConceptsTests.RequireTests/fullBasketsComeUp()",
          seed: "0x5eed")
      ])
    try passes(
      "classify-passes",
      [
        Failing(
          name: "eighteen", test: "ConceptsTests.RequireTests/basketsOfEighteenComeUp()",
          seed: "0x5eed")
      ])
  }
}
