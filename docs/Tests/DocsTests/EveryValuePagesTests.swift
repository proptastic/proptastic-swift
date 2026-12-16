// Every value: a fee checked for every value, a waiver that fails, too many values, and the hint a
// random pass gives.
import Testing

@Suite struct EveryValuePagesTests {
  @Test func theRunsAreTheEveryValuePages() throws {
    try failures(
      "every-value",
      [
        Failing(
          name: "waived",
          test: "ConceptsTests.EveryValueFailingTests/anUrgentBuyOfUpToTwoLotsIsFree()",
          seed: "0x5eed"),
        Failing(
          name: "too-many",
          test: "ConceptsTests.EveryValueFailingTests/aFeeIsNeverMoreThanALotForAnyCount()",
          seed: "0x5eed"),
      ])
    try passes(
      "every-value-passes",
      [
        Failing(
          name: "fee", test: "ConceptsTests.EveryValueTests/aFeeIsNeverMoreThanALotEach()",
          seed: "0x5eed"),
        Failing(
          name: "hint", test: "ConceptsTests.EveryValueTests/aFeeIsNeverMoreThanALot()",
          seed: "0x5eed"),
      ])
  }
}
