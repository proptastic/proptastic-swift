// Stateful testing: each way of writing steps, and the run it finds or replays.
import Testing

@Suite struct StatefulPagesTests {
  @Test func theFailuresAreTheStatefulPage() throws {
    try failures(
      "stateful",
      [
        stateful("by-hand", "theBankKeepsItsBooks()"),
        stateful("pinned", "theBankKeepsItsBooksPinned()"),
        stateful("from-state", "aWithdrawalThePurseCoversIsPaid()"),
        stateful("built", "theBuiltBankKeepsItsBooks()"),
        stateful("built-pinned", "theBuiltBankKeepsItsBooksPinned()"),
        stateful("handles", "accountsOpenedAsNeededKeepTheBooks()"),
        stateful("handles-pinned", "accountsOpenedAsNeededKeepTheBooksPinned()"),
        stateful("handles-built", "builtAccountsKeepTheBooks()"),
        stateful("handles-built-pinned", "builtAccountsKeepTheBooksPinned()"),
        stateful("handles-by-name", "aStepByNameTakesTheSameReference()"),
      ])
  }
}

/// The stateful page's property `test`, captured as `name`, at seed 0x1.
private func stateful(_ name: String, _ test: String) -> Failing {
  Failing(name: name, test: "StepsTests.StatefulTests/" + test, seed: "0x1")
}
