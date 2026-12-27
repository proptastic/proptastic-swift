// Every state: a crossing that passes in each, a hasty one that fails, and a state that leaves
// something out.
import Testing

@Suite struct EveryStatePagesTests {
  @Test func theRunsAreTheEveryStateSections() throws {
    try failures(
      "every-state",
      [
        Failing(
          name: "hasty",
          test: "ConceptsTests.EveryStateFailingTests/oneHastyLightIsAlwaysRed()", seed: "0x5eed"),
        Failing(
          name: "left-out",
          test: "ConceptsTests.EveryStateFailingTests/oneLightIsAlwaysRedByTheNorthAlone()",
          seed: "0x5eed"),
      ])
    try passes(
      "every-state-passes",
      [
        Failing(
          name: "crossing", test: "ConceptsTests.EveryStateTests/oneLightIsAlwaysRed()",
          seed: "0x5eed")
      ])
  }
}
