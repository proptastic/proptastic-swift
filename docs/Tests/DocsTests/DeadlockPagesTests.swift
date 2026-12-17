// "Finding a deadlock": the inherited desk's moves on two threads, which deadlock, and the fix's
// passes, drawn and on the trace TLC found.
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
    let passing = { (name: String, test: String) in
      Failing(name: name, test: "StepsTests.DeadlockPassesTests/\(test)()", seed: "0x2")
    }
    try passes(
      "deadlock-passes",
      [
        passing("fixed", "theFixNeverDeadlocks"),
        passing("pinned", "theTraceTLCFoundStaysFixed"),
      ])
  }
}
