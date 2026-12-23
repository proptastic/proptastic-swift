// proptastic.io's first example: the bill that loses a cent, and its counterexample pinned.
import Testing

@Suite struct BillPagesTests {
  @Test func theFailuresAreTheSites() throws {
    try failures(
      "bill",
      [
        Failing(
          name: "failure", test: "BillTests.BillTests/splittingABillKeepsEveryCent()",
          seed: "0x3a9b3a170143cbac"),
        Failing(
          name: "pinned", test: "BillTests.BillPinnedTests/splittingABillKeepsEveryCent()",
          seed: "0x3a9b3a170143cbac"),
      ])
  }
}
