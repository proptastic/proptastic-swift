// Test first, and its refactor: each red as it prints, and the first in the agent format.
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
          name: "agent", test: "PagingTests.StubTests/everyItemHasAPlace()", seed: "0x5eed",
          under: ["PROPTASTIC_AGENT": "1"]),
        Failing(
          name: "constant", test: "PagingTests.ConstantTests/everyItemHasAPlace()", seed: "0x5eed"),
        Failing(
          name: "last-page", test: "PagingTests.OneEachFailingTests/theLastPageIsNeverEmpty()",
          seed: "0x5eed"),
        Failing(
          name: "round-down", test: "PagingTests.RoundDownTests/everyItemHasAPlace()",
          seed: "0x5eed"),
        Failing(
          name: "refactor", test: "PagingTests.RefactorFailingTests/theLastPageIsNeverEmpty()",
          seed: "0x5eed"),
        Failing(
          name: "agrees", test: "PagingTests.RefactorFailingTests/agreesWithTheCodeItReplaces()",
          seed: "0x5eed"),
      ] + roundUp)
  }
}

/// The round-up step's crash, on each system: a trap's signal is the processor's, SIGTRAP on Apple
/// silicon and SIGILL on Linux's x86_64.
private let roundUp = [
  Failing(
    name: "round-up", test: "PagingTests.RoundUpTests/everyItemHasAPlace()", seed: "0x5eed",
    only: .macOS, crashes: true),
  Failing(
    name: "round-up-linux", test: "PagingTests.RoundUpTests/everyItemHasAPlace()", seed: "0x5eed",
    only: .linux, crashes: true),
]
