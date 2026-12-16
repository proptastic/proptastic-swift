// The cheatsheet: sorting through a set, which drops what's repeated, a bank's steps, and a counter on threads.
import Testing

@Suite struct CheatsheetPagesTests {
  @Test func theFailuresAreTheCheatsheets() throws {
    try failures(
      "cheatsheet",
      [
        Failing(
          name: "by-set",
          test: "CheatsheetTests.CheatsheetFailingTests/bySetKeepsSize()",
          seed: "0x5eed"),
        Failing(
          name: "steps",
          test: "CheatsheetTests.CheatsheetStepsTests/theBankKeepsItsBooks()",
          seed: "0x5eed"),
        Failing(
          name: "threads",
          test: "CheatsheetTests.CheatsheetThreadsTests/eachNextIsNew()",
          seed: "0x5eed"),
      ])
  }
}
