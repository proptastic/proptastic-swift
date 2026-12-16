// "Follow a model" and the design guides: the desk against spec Reserve, the race it finds and
// the fix that keeps it out. Each runs where TLC is given, which checks a failure's invariants.
import Testing

@Suite(.enabled(if: tlc != nil, "needs TLC: set PROPTASTIC_TEST_TLC to its tla2tools.jar"))
struct ReservePagesTests {
  @Test func theRunsAreTheReservePages() throws {
    try failures(
      "reserve", [withTLC("race", "StepsTests.ReserveTests/aCheckThenExecuteDeskDoesnt()")])
    try passes(
      "reserve-passes",
      [
        withTLC("follows", "StepsTests.ReservePassesTests/theDeskFollowsTheSpec()"),
        withTLC("keep-the-fix", "StepsTests.ReservePassesTests/theFixKeepsTheRaceOut()"),
      ])
  }
}
