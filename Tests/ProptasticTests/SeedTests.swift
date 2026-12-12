import Testing

@testable import Proptastic

@Suite struct SeedTests {
  @Test(arguments: [
    ("0x5eed", 0x5eed), ("0X5EED", 0x5eed), (" 0x1 ", 1), ("0xffffffffffffffff", UInt64.max),
    ("0x0", 0),
  ])
  func readsHex(text: String, value: UInt64) {
    #expect(Seed(parsing: text)?.value == value)
  }

  @Test(arguments: [
    "12345", "5eed", "0x", "0x10000000000000000", "0x00000000000000001", "0xg", "", " ", "-0x1",
    "0x-1", "0x+1", "0x\u{FF11}", "0x 1",
  ])
  func refusesAnythingElse(text: String) {
    #expect(Seed(parsing: text) == nil)
  }

  @Test(arguments: [(0x5eed, "0x5eed"), (0, "0x0"), (UInt64.max, "0xffffffffffffffff")])
  func printsAsFailuresDo(value: UInt64, text: String) {
    #expect(Seed(value).description == text)
  }

  @Test func printsWhatItReads() {
    for value: UInt64 in [0, 1, 0x5eed, 1 << 63, .max] {
      #expect(Seed(parsing: Seed(value).description) == Seed(value))
    }
  }

  @Test func aBareNumberIsOfferedBothWays() {
    #expect(
      Seed.refusal(of: "12345", where: "PROPTASTIC_SEED") == """
        proptastic: PROPTASTIC_SEED is 12345, which isn't a seed. Seeds are 0x and hex digits, \
        as failures print them.
          PROPTASTIC_SEED=0x12345
          (or 0x3039, if 12345 was decimal)
        """)
  }

  @Test func hexWithoutItsPrefixIsGivenOne() {
    #expect(
      Seed.refusal(of: "5EED", where: "PROPTASTIC_SEED") == """
        proptastic: PROPTASTIC_SEED is 5EED, which isn't a seed. Seeds are 0x and hex digits, \
        as failures print them.
          PROPTASTIC_SEED=0x5eed
        """)
  }

  @Test func anythingElseIsShownASeed() {
    #expect(
      Seed.refusal(of: "", where: "PROPTASTIC_SEED") == """
        proptastic: PROPTASTIC_SEED is empty, which isn't a seed. Seeds are 0x and hex digits, \
        as failures print them.
          PROPTASTIC_SEED=0x5eed
        """)
  }

  @Test func hexWithAStrayCharacterIsShownASeed() {
    #expect(Seed.refusal(of: "5eeg", where: "PROPTASTIC_SEED").hasSuffix("PROPTASTIC_SEED=0x5eed"))
  }

  @Test(arguments: ["+5", "5+", "\u{FF11}\u{FF12}", "1_000"])
  func onlyPlainDigitsAreOfferedAsDecimal(said: String) {
    #expect(!Seed.refusal(of: said, where: "PROPTASTIC_SEED").contains("decimal"))
  }

  @Test(arguments: [
    ("abcdef0123456789", true), ("ABCDEF", true), ("", false), ("g", false),
    ("abcdef01234567890", false), ("\u{FF41}", false), ("+1", false),
  ])
  func hexDigitsAreAsciiAndAtMostSixteen(said: String, hex: Bool) {
    #expect(Seed.hexDigitsOnly(Substring(said)) == hex)
  }

  @Test(arguments: [
    ("1234567890123456789", true), ("0", true), ("", false), ("12345678901234567890", false),
    ("1a", false), ("\u{FF11}", false),
  ])
  func decimalDigitsAreAsciiAndFitSixtyFourBits(said: String, decimal: Bool) {
    #expect(Seed.decimalDigitsOnly(said) == decimal)
  }

  @Test func tooManyDecimalDigitsAreNotOfferedAsDecimal() {
    let said = "12345678901234567890"
    #expect(!Seed.refusal(of: said, where: "PROPTASTIC_SEED").contains("decimal"))
  }

  @Test(arguments: [("  a b  ", "a b"), ("\t\n", ""), ("", ""), ("x", "x")])
  func trimsOnlyTheEnds(text: String, trimmed: String) {
    #expect(text.trimmingWhitespace() == trimmed)
  }
}
