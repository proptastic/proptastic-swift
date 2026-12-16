// "Concurrency": the account raced on two threads, from 100 and from empty, and the race pinned.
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
      ])
  }
}
