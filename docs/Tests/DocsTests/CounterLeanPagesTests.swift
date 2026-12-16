// The counter in Lean: the counter against the Lean model, with its bug and fixed. Each runs
// where Lake is, the models built by it first.
import Testing

@Suite(.enabled(if: lake != nil, "needs Lean: lake on the PATH or in ~/.elan/bin"))
struct CounterLeanPagesTests {
  @Test func theRunsAreTheCounterInLeanPage() throws {
    let models = try leanModels("counter-lean", lake: try #require(lake))
    let under = ["PROPTASTIC_MODELS": models]
    try failures(
      "counter-lean",
      [
        Failing(
          name: "follows", test: "StepsTests.CounterLeanTests/theCounterFollowsItsLeanModel()",
          seed: "0x5eed", under: under)
      ])
    try passes(
      "counter-lean-passes",
      [
        Failing(
          name: "fixed", test: "StepsTests.CounterLeanFixedTests/theCounterFollowsItsLeanModel()",
          seed: "0x5eed", under: under)
      ])
  }
}
