// "Async code": takes from a shelf on two threads' tasks, the race found and pinned.
import Testing

@Suite struct AsyncPagesTests {
  @Test func theFailuresAreTheAsyncPage() throws {
    let failing = { (name: String, test: String) in
      Failing(name: name, test: "StepsTests.AsyncTests/\(test)()", seed: "0x90")
    }
    try failures(
      "async-code",
      [
        failing("at-once", "takesAtOnceKeepTheShelf"),
        failing("pinned", "takesAtOnceKeepTheShelfPinned"),
      ])
  }
}
