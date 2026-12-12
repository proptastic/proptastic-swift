import Testing

@testable import Proptastic

@Suite struct SettingsTests {
  @Test func nothingSetIsTheDefaults() throws {
    #expect(try Settings(environment: [:]) == Settings())
  }

  @Test func eachSettingIsRead() throws {
    let settings = try Settings(environment: [
      "PROPTASTIC_SEED": "0x5eed", "PROPTASTIC_TRIES": "40", "PROPTASTIC_SHRINK": "false",
    ])
    #expect(settings == Settings(seed: Seed(0x5eed), tries: 40, shrink: false))
  }

  @Test(arguments: ["", " ", "\t"])
  func aBlankSettingIsNotSet(blank: String) throws {
    let environment = Dictionary(
      uniqueKeysWithValues: Setting.allCases.map { ($0.variable, blank) })
    #expect(try Settings(environment: environment) == Settings())
  }

  @Test(arguments: ["FALSE", "False", " false "])
  func shrinkIsOffForFalseInAnyCase(said: String) throws {
    #expect(try Settings(environment: ["PROPTASTIC_SHRINK": said]).shrink == false)
  }

  @Test(arguments: ["true", "no", "0"])
  func shrinkStaysOnForAnythingElse(said: String) throws {
    #expect(try Settings(environment: ["PROPTASTIC_SHRINK": said]).shrink == true)
  }

  @Test func zeroTriesIsAReplay() throws {
    #expect(try Settings(environment: ["PROPTASTIC_TRIES": "0"]).tries == 0)
  }

  @Test(arguments: ["-1", "ten", "1.5"])
  func triesThatArentAWholeNumberAreRefused(said: String) {
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_TRIES is \(said), which isn't a whole number of tries.")
    ) {
      try Settings(environment: ["PROPTASTIC_TRIES": said])
    }
  }

  @Test func aSeedThatIsntOneIsRefusedWithTheLineToUse() {
    #expect(throws: SettingError(Seed.refusal(of: "12345", where: "PROPTASTIC_SEED"))) {
      try Settings(environment: ["PROPTASTIC_SEED": " 12345 "])
    }
  }

  @Test func eachSettingIsNamedByItsVariable() {
    #expect(
      Setting.allCases.map(\.variable) == [
        "PROPTASTIC_SEED", "PROPTASTIC_TRIES", "PROPTASTIC_SHRINK",
      ])
  }
}
