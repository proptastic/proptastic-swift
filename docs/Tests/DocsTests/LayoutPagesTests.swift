// Failure output: a long counterexample, a name shown safely, and a test's display name.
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
        Failing(
          name: "shown-by-name",
          test: "ConceptsTests.LayoutTests/WhenSorting/keepsSizeNamed()",
          seed: "0x5eed", shownAs: "sorting keeps every element"),
      ])
  }
}
