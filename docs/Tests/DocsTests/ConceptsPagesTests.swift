// The concept pages, and the bank account the reading pages read.
import Testing

@Suite struct ConceptsPagesTests {
  @Test func theFailureIsTheBankAccounts() throws {
    try failures(
      "bank-account",
      [
        Failing(
          name: "step-2", test: "BankTests.BankWithAFeeTests/aTransferWithAFeeKeepsTheTotal()",
          seed: "0x4f1c2a9e7b3d5f60")
      ])
  }

  @Test func theFailuresAreTheReadingPages() throws {
    try failures(
      "reading",
      [
        Failing(
          name: "a-pin-that-fails", test: "ConceptsTests.ReadingTests/sortBySetKeepsSize()",
          seed: "0x5eed"),
        Failing(
          name: "a-basket", test: "ConceptsTests.ReadingTests/aBasketCostsUnderAThousand()",
          seed: "0x5eed"),
      ])
  }

  @Test func theFailuresAreTheShrinkingPages() throws {
    let basket = "ConceptsTests.ShrinkingTests/aSmallBasketCostsUnderAHundred()"
    try failures(
      "shrinking",
      [
        Failing(
          name: "as-found", test: basket, seed: "0x5eed", under: ["PROPTASTIC_SHRINK": "false"]),
        Failing(name: "shrunk", test: basket, seed: "0x5eed"),
        Failing(
          name: "a-short-name", test: "ConceptsTests.ShrinkingTests/aNameFitsTheField()",
          seed: "0x5eed"),
        Failing(
          name: "flaky", test: "ConceptsTests.ShrinkingTests/theCacheAnswersTheListPrice()",
          seed: "0x5eed"),
      ])
  }
}
