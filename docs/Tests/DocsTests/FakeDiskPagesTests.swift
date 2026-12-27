// The guide on testing a fake: the call a fake disk answers and a real one refuses.
import Testing

@Suite struct FakeDiskPagesTests {
  @Test func theFailureIsTheFakeDiskPages() throws {
    try failures(
      "faking",
      [
        Failing(
          name: "rename",
          test: "StepsTests.FakeDiskFailingTests/theFakeDoesWhatTheRealDiskDoes()",
          seed: "0x5eed")
      ])
  }
}
