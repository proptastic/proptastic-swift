// The files a failure leaves, as the files reference, the corpus, counterexamples and choices
// pages show them: the bank's with a fee, and the digits that add up to ten.
import Testing

@Suite struct FilesPagesTests {
  @Test func theFilesAreThePages() throws {
    let bank = "BankTests.BankWithAFeeTests/aTransferWithAFeeKeepsTheTotal()"
    let named = "BankTests.BankWithAFeeTests_aTransferWithAFeeKeepsTheTotal__-2bf35cab"
    let seed = "0x4f1c2a9e7b3d5f60"
    try files(
      "bank-account-files",
      [
        Leaving(
          name: "counterexample", test: bank, seed: seed, file: .counterexample,
          named: "\(named).txt"),
        Leaving(
          name: "manifest", test: bank, seed: seed, file: .manifest, named: "properties.json"),
        Leaving(name: "event", test: bank, seed: seed, file: .event, named: "\(named).json"),
        Leaving(name: "corpus-entry", test: bank, seed: seed, file: .corpusEntry, named: named),
      ])
    let digits = "ConceptsTests.ChoicesTests/digitsAddUpToUnderTen()"
    try failures("choices", [Failing(name: "digits", test: digits, seed: "0x5eed")])
    try files(
      "choices-files",
      [
        Leaving(
          name: "choices", test: digits, seed: "0x5eed", file: .counterexample,
          named: "ConceptsTests.ChoicesTests_digitsAddUpToUnderTen__-2a1091ab.txt")
      ])
  }
}
