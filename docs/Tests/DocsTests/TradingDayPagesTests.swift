// "From design to code", what the spec leaves out: a desk a release opens as new, which the day's
// steps find past the limit.
import Testing

@Suite struct TradingDayPagesTests {
  @Test func theRunsAreTheTradingDayPage() throws {
    try failures(
      "trading-day",
      [
        Failing(
          name: "restarted", test: "StepsTests.TradingDayTests/aDeskRestartedAsNewDoesnt()",
          seed: "0x5eed")
      ])
  }
}
