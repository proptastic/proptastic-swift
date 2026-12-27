// The guide on writes that fail: a save that loses the old list, and a payment charged twice.
import Testing

@Suite struct FailingWritesPagesTests {
  @Test func theFailuresAreTheFailingWritesPages() throws {
    try failures(
      "failing",
      [
        Failing(
          name: "in-place",
          test: "DomainsTests.FailingWritesFailingTests/aFailedSaveKeepsTheOldList()",
          seed: "0x5eed"),
        Failing(
          name: "charged-twice",
          test: "DomainsTests.FailingWritesFailingTests/anOrderIsChargedOnce()",
          seed: "0x5eed"),
      ])
  }
}
