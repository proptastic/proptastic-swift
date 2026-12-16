// Test first, and its refactor: each red as it prints.
import Testing

@Suite struct TestFirstPagesTests {
  @Test func theFailuresAreTheTestFirstPages() throws {
    try failures(
      "test-first",
      [
        Failing(
          name: "stub", test: "PagingTests.StubTests/everyItemHasAPlace()", seed: "0x5eed"),
        Failing(
          name: "pinned", test: "PagingTests.PinnedTests/everyItemHasAPlace()", seed: "0x5eed"),
        Failing(
          name: "constant", test: "PagingTests.ConstantTests/everyItemHasAPlace()", seed: "0x5eed"),
        Failing(
          name: "last-page", test: "PagingTests.OneEachFailingTests/theLastPageIsNeverEmpty()",
          seed: "0x5eed"),
        Failing(
          name: "round-down", test: "PagingTests.RoundDownTests/everyItemHasAPlace()",
          seed: "0x5eed"),
        Failing(
          name: "round-up", test: "PagingTests.RoundUpTests/everyItemHasAPlace()", seed: "0x5eed",
          crashes: true),
        Failing(
          name: "refactor", test: "PagingTests.RefactorFailingTests/theLastPageIsNeverEmpty()",
          seed: "0x5eed"),
        Failing(
          name: "agrees", test: "PagingTests.RefactorFailingTests/agreesWithTheCodeItReplaces()",
          seed: "0x5eed"),
      ])
  }
}
