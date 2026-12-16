// "Finding a deadlock": the inherited desk's moves on two threads, which deadlock.
import Testing

@Suite struct DeadlockPagesTests {
  @Test func theFailureIsTheDeadlockPage() throws {
    try failures(
      "deadlock",
      [
        Failing(
          name: "inherited", test: "StepsTests.DeadlockTests/theInheritedDeskNeverDeadlocks()",
          seed: "0x2")
      ])
  }
}
