// "Concurrency": the account raced on two threads, from 100 and from empty, the race pinned, and
// the fix's pass.
import Testing

@Suite struct ConcurrencyPagesTests {
  @Test func theFailuresAreTheConcurrencyPage() throws {
    let failing = { (name: String, test: String) in
      Failing(name: name, test: "StepsTests.ConcurrencyTests/\(test)()", seed: "0x90")
    }
    try failures(
      "concurrency",
      [
        failing("at-once", "withdrawalsAtOnceKeepTheBooks"),
        failing("first", "withdrawalsFromAnEmptyAccountKeepTheBooks"),
        failing("pinned", "withdrawalsAtOnceKeepTheBooksPinned"),
        failing("follows", "withdrawalsAtOnceFollowAPlainAccount"),
      ])
    try passes(
      "concurrency-passes",
      [
        Failing(
          name: "fixed", test: "StepsTests.ConcurrencyPassesTests/theFixKeepsTheBooks()",
          seed: "0x90"),
        Failing(
          name: "follows",
          test: "StepsTests.ConcurrencyPassesTests/theFixFollowsAPlainAccount()", seed: "0x90"),
      ])
  }
}
