// The domains guide: a trade whose value overflows, and an assume that rejects too much.
import Testing

@Suite struct DomainsPagesTests {
  @Test func theFailuresAreTheDomainsPages() throws {
    try failures(
      "domains",
      [
        Failing(
          name: "trade-value",
          test: "DomainsTests.DomainsFailingTests/aTradesValueIsItsQuantityTimesItsPrice()",
          seed: "0x5eed"),
        Failing(
          name: "assume-too-much",
          test: "DomainsTests.DomainsFailingTests/clampingIntoOneValueGivesThatValue()",
          seed: "0x5eed"),
      ])
  }
}
