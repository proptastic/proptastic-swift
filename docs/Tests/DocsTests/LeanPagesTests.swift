// The counter in Lean, and From design to code's walkthrough: each against its Lean model, with
// its bug and fixed. Each runs where Lake is, the models built by it first.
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

@Suite(.enabled(if: lake != nil, "needs Lean: lake on the PATH or in ~/.elan/bin"))
struct WalkthroughPagesTests {
  @Test func theRunsAreTheWalkthroughPage() throws {
    let models = try leanModels("walkthrough", lake: try #require(lake))
    let under = ["PROPTASTIC_MODELS": models]
    try failures(
      "walkthrough",
      [
        Failing(
          name: "off-by-one", test: "StepsTests.WalkthroughTests/anOffByOneDeskDoesnt()",
          seed: "0x5eed", under: under)
      ])
    try passes(
      "walkthrough-passes",
      [
        Failing(
          name: "follows", test: "StepsTests.WalkthroughPassesTests/theDeskFollowsTheModel()",
          seed: "0x5eed", under: under)
      ])
  }
}
