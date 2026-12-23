// The recursive guide: a printer that drops the brackets a subtraction needs, and a search tree
// that loses a branch.
import Testing

@Suite struct RecursivePagesTests {
  @Test func theFailuresAreTheRecursivePages() throws {
    try failures(
      "recursive",
      [
        Failing(
          name: "reads-back",
          test: "DomainsTests.RecursiveFailingTests/whatIsPrintedReadsBack()", seed: "0x5eed"),
        Failing(
          name: "only-that-key",
          test: "DomainsTests.RecursiveFailingTests/removingAKeyKeepsTheOthers()",
          seed: "0x5eed"),
      ])
  }
}
