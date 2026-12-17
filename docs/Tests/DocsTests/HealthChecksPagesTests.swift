// Health checks: what a property that runs differently from the same choices, and one that draws
// slowly, warn of as they pass.
import Testing

@Suite struct HealthChecksPagesTests {
  @Test func theWarningsAreTheHealthChecksPage() throws {
    try warns(
      "health-checks",
      [
        Failing(
          name: "nondeterministic",
          test: "ConceptsTests.HealthWarningTests/anOrderIsPricedBelowItsTotal()",
          seed: "0x5eed"),
        Failing(
          name: "slow", test: "ConceptsTests.HealthWarningTests/aCredentialMatchesItsPassword()",
          seed: "0x5eed"),
      ])
  }
}
