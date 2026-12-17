// The quickstart page: the property it has you write, failing as it shows, failing again on the
// example it has you pin, and failing in the agent format.
import Testing

@Suite struct QuickstartTests {
  @Test func theFailuresAreTheQuickstarts() throws {
    try failures(
      "quickstart",
      [
        Failing(name: "first", test: "SortTests.SortTests/sortKeepsSize()", seed: "0x5eed"),
        Failing(name: "pinned", test: "SortTests.SortPinnedTests/sortKeepsSize()", seed: "0x5eed"),
        Failing(
          name: "agent", test: "SortTests.SortTests/sortKeepsSize()", seed: "0x5eed",
          under: ["PROPTASTIC_AGENT": "1"]),
      ])
  }
}
