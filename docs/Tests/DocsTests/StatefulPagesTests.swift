// Stateful testing: each way of writing steps, and the run it finds or replays.
import Testing

@Suite struct StatefulPagesTests {
  @Test func theFailuresAreTheStatefulPage() throws {
    try failures(
      "stateful",
      [
        stateful("by-hand", "theBankKeepsItsBooks()"),
        stateful("pinned", "theBankKeepsItsBooksPinned()"),
        // Java's and Rust's seed for the same run, which finds it.
        stateful("as-values", "everyOperationKeepsTheBooks()", seed: "0x5eed"),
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

/// The stateful page's property `test`, captured as `name`, at `seed`, 0x1 unless said.
private func stateful(_ name: String, _ test: String, seed: String = "0x1") -> Failing {
  Failing(name: name, test: "StepsTests.StatefulTests/" + test, seed: seed)
}
