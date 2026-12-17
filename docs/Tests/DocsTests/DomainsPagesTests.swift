// The domains guide: a trade whose value overflows, an assume that rejects too much, and the
// health checks a filter and a large input fail.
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
        Failing(
          name: "health-round-lots",
          test: "DomainsTests.HealthTests/aRoundLotIsAWholeNumberOfHundreds()",
          seed: "0x5eed"),
        Failing(
          name: "health-large", test: "DomainsTests.HealthTests/aDocumentSurvivesARoundTrip()",
          seed: "0x5eed"),
      ])
  }
}
