// Follow a model: the counter's run of increments, found and pinned.
import Testing

@Suite struct FollowingPagesTests {
  @Test func theFailuresAreTheFollowingPage() throws {
    try failures(
      "following",
      [
        Failing(
          name: "first", test: "StepsTests.FollowingTests/theCounterFollowsItsModel()",
          seed: "0x5eed"),
        Failing(
          name: "pinned", test: "StepsTests.FollowingTests/theCounterFollowsItsModelPinned()",
          seed: "0x5eed"),
      ])
  }
}
