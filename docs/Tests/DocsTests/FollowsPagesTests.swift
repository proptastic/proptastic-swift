// Follow a model: the desk against its model, and orders that can't breach the limit.
import Testing

@Suite struct FollowsPagesTests {
  @Test func theRunsAreTheFollowsPage() throws {
    try failures(
      "follows",
      [
        Failing(
          name: "the-desk", test: "ModelsTests.FollowsTests/theDeskFollowsTheModel()",
          seed: "0x5eed")
      ])
    try passes(
      "follows-passes",
      [
        Failing(
          name: "small-orders", test: "ModelsTests.SmallOrdersTests/smallOrdersAllFit()",
          seed: "0x5eed")
      ])
  }
}
