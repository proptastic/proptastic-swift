// "From code to design": the inherited desk against the spec backed out of it, and against the
// design. Each runs where TLC is given, which checks a failure's invariants.
import Testing

@Suite(.enabled(if: tlc != nil, "needs TLC: set PROPTASTIC_TEST_TLC to its tla2tools.jar"))
struct InheritedPagesTests {
  @Test func theRunsAreTheFromCodeToDesignPage() throws {
    try failures(
      "inherited",
      [withTLC("design", "StepsTests.InheritedTests/theInheritedDeskDoesntFollowTheDesign()")])
    try passes(
      "inherited-passes",
      [
        withTLC(
          "follows", "StepsTests.InheritedPassesTests/theDeskFollowsTheSpecBackedOutOfIt()")
      ])
  }
}
