// With your test framework: the quickstart's property under XCTest. What XCTest prints around
// proptastic's report is its own, and Apple's XCTest on a Mac and swift-corelibs-xctest on Linux
// print it differently, so each system's capture is its own.
import Testing

@Suite struct FrameworksTests {
  @Test func theFailuresAreTheFrameworksPages() throws {
    let test = "SortTests.SortXCTests/testSortKeepsSize"
    try failures(
      "frameworks",
      [
        Failing(
          name: "xctest-macos", test: test, seed: "0x5eed", framework: .xctest, only: .macOS),
        Failing(
          name: "xctest-linux", test: test, seed: "0x5eed", framework: .xctest, only: .linux),
      ])
  }
}
