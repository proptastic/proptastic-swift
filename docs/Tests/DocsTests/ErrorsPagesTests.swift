// Errors: a seed written as a plain number, bounds the wrong way round, a regular expression that
// can't be drawn, a health check that doesn't exist, and too many threads.
import Testing

@Suite struct ErrorsPagesTests {
  @Test func theRefusalsAreTheErrorsPages() throws {
    try failures(
      "errors",
      [
        Failing(
          name: "bounds", test: "ConceptsTests.ErrorsTests/aQuantityIsPositive()", seed: "0x5eed"),
        Failing(
          name: "allow", test: "ConceptsTests.ErrorsTests/aListIsAllowedToBeLong()",
          seed: "0x5eed"),
        Failing(name: "regex", test: "ConceptsTests.ErrorsTests/aCodeIsNotAWord()", seed: "0x5eed"),
        Failing(
          name: "threads", test: "ConceptsTests.ErrorsTests/manyHandsOnOneList()", seed: "0x5eed"),
      ])
    try failures(
      "seeds",
      [
        Failing(
          name: "a-decimal-seed",
          test: "ConceptsTests.ReadingTests/aBasketCostsUnderAThousand()",
          seed: "0x5eed",
          under: ["PROPTASTIC_SEED": "12345"])
      ])
  }
}
