// The cheatsheet: sorting through a set, which drops what's repeated.
import Testing

@Suite struct CheatsheetPagesTests {
  @Test func theFailuresAreTheCheatsheets() throws {
    try failures(
      "cheatsheet",
      [
        Failing(
          name: "by-set",
          test: "CheatsheetTests.CheatsheetFailingTests/bySetKeepsSize()",
          seed: "0x5eed")
      ])
  }
}
