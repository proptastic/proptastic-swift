// The cheatsheet: sorting through a set, which drops what's repeated, and a bank's steps.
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
      ])
  }
}
