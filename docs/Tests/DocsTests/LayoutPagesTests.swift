// Failure output: a counterexample too long for its line, and a name shown safely.
import Testing

@Suite struct LayoutPagesTests {
  @Test func theFailuresAreTheLayoutPages() throws {
    try failures(
      "layout",
      [
        Failing(
          name: "a-long-order",
          test: "ConceptsTests.LayoutTests/aLongOrderStaysUnderAMillion()",
          seed: "0x5eed"),
        Failing(
          name: "a-name",
          test: "ConceptsTests.LayoutTests/aNameHasNoControlCharacters()",
          seed: "0x5eed"),
      ])
  }
}
