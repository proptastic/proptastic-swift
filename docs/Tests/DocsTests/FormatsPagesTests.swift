// Formats: a checkout that writes into `.Git`, and a quantity that loses what was typed.
import Testing

@Suite struct FormatsPagesTests {
  @Test func theFailuresAreTheFormatsPages() throws {
    try failures(
      "formats",
      [
        Failing(
          name: "base64-non-canonical",
          test: "FormatsTests.FormatsFailingTests/onlyOneTextDecodesToTheseBytes()",
          seed: "0x5eed"),
        Failing(
          name: "paths-checkout",
          test: "FormatsTests.FormatsFailingTests/aCheckoutNeverWritesIntoDotGit()",
          seed: "0x5eed"),
        Failing(
          name: "numerals-quantity",
          test: "FormatsTests.FormatsFailingTests/aQuantityReadsAsItWasTyped()",
          seed: "0x5eed"),
      ])
  }
}
