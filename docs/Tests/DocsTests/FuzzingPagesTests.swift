// Coverage-guided fuzzing: a domain that builds headers whole finds the reader's bug in a plain run.
import Testing

@Suite struct FuzzingPagesTests {
  /// The division by zero traps, and a trap's signal is the processor's: SIGTRAP on Apple silicon
  /// and SIGILL on Linux's x86_64.
  @Test func aHeaderBuiltWholeFindsTheBug() throws {
    try failures(
      "fuzzing",
      [
        Failing(
          name: "headers", test: "FuzzingTests.HeadersTests/anyHeaderReadsOrNone()", seed: "0x1",
          only: .macOS, olderSwift: true, crashes: true),
        Failing(
          name: "headers-linux", test: "FuzzingTests.HeadersTests/anyHeaderReadsOrNone()",
          seed: "0x1", only: .linux, crashes: true),
      ])
  }
}
