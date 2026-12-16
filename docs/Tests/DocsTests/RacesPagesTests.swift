// "Races in plain code": the counter's lost update and the books' deadlock.
import Testing

@Suite struct RacesPagesTests {
  @Test func theFailuresAreTheRacesPage() throws {
    let failing = { (name: String, test: String) in
      Failing(name: name, test: "StepsTests.RacesTests/\(test)()", seed: "0x1")
    }
    try failures(
      "races",
      [
        failing("lost-update", "aLostUpdateIsFound"),
        failing("deadlock", "aDeadlockThroughTwoMutexesIsFound"),
      ])
  }
}
