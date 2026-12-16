// Language types: a comparison that forgets its counters are unsigned.
import Testing

@Suite struct LanguageTypesPagesTests {
  @Test func theFailureIsThePages() throws {
    try failures(
      "language-types",
      [
        Failing(
          name: "unsigned-past",
          test: "DomainsTests.LanguageTypesFailingTests/aLargerCounterIsPast()", seed: "0x5eed")
      ])
  }
}
