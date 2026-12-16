// The quickstart page: the property it has you write, failing as it shows, and failing again on
// the example it has you pin.
import Testing

@Suite struct QuickstartTests {
  @Test func theFailuresAreTheQuickstarts() throws {
    try failures(
      "quickstart",
      [
        Failing(name: "first", test: "SortTests.SortTests/sortKeepsSize()", seed: "0x5eed"),
        Failing(name: "pinned", test: "SortTests.SortPinnedTests/sortKeepsSize()", seed: "0x5eed"),
      ])
  }
}
