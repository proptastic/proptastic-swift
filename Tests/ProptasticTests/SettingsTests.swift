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

  @Test func theFilesSettingsAreRead() throws {
    let settings = try Settings(environment: [
      "PROPTASTIC_DIR": " out/props ", "PROPTASTIC_EVENTS": "False", "PROPTASTIC_REPLAY": "FALSE",
      "PROPTASTIC_CORPUS": "off", "PROPTASTIC_CORPUS_RECORD": "True",
    ])
    #expect(settings.dir == "out/props")
    #expect(!settings.events)
    #expect(!settings.replay)
    #expect(settings.corpus == "off")
    #expect(settings.corpusRecord)
    let kept = try Settings(environment: [
      "PROPTASTIC_EVENTS": "no", "PROPTASTIC_REPLAY": "0", "PROPTASTIC_CORPUS_RECORD": "yes",
    ])
    #expect(kept.events && kept.replay && !kept.corpusRecord)
    #expect(kept.dir == nil && kept.corpus == nil)
  }

  @Test func anUnstartedLeanModelSkipsUnlessCIOrTheSwitchSaysOff() throws {
    let skips = { (environment: [String: String]) in
      try Settings(environment: environment).modelUnavailableSkips
    }
    #expect(try skips([:]))
    #expect(try skips(["CI": ""]))
    #expect(try !skips(["CI": "true"]))
    #expect(try !skips(["PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "off"]))
    #expect(try skips(["PROPTASTIC_MODEL_UNAVAILABLE_SKIP": " on "]))
    #expect(try skips(["CI": "1", "PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "on"]))
    #expect(try !skips(["CI": "1", "PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "off"]))
  }

  @Test(arguments: ["ON", "true", "1", "skip"])
  func theSkipSwitchTakesOnlyOnOrOff(said: String) {
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_MODEL_UNAVAILABLE_SKIP is \(said), and takes on or off: whether a "
          + "property whose Lean model can't start is skipped")
    ) {
      try Settings(environment: ["PROPTASTIC_MODEL_UNAVAILABLE_SKIP": said])
    }
  }

  @Test func theProfileIsReadInAnyCaseAndLocalUnlessSaid() throws {
    #expect(try Settings(environment: [:]).profile == .local)
    #expect(try Settings(environment: ["PROPTASTIC_PROFILE": " PR "]).profile == .pr)
    #expect(try Settings(environment: ["PROPTASTIC_PROFILE": "Nightly"]).profile == .nightly)
    #expect(try Settings(environment: ["PROPTASTIC_PROFILE": "local"]).profile == .local)
  }

  @Test(arguments: ["ci", "fast", "prs"])
  func aProfileThatIsntOneIsRefused(said: String) {
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_PROFILE is \(said), and takes local, pr or nightly: how much a "
          + "run spends")
    ) {
      try Settings(environment: ["PROPTASTIC_PROFILE": said])
    }
  }

  @Test func eachProfileMakesItsTriesUnlessTheTriesSettingSays() throws {
    let profiled = { (profile: String) in
      try Settings(environment: ["PROPTASTIC_PROFILE": profile])
    }
    #expect(try profiled("local").tries(chain: 40) == 40)
    #expect(try profiled("pr").tries(chain: 40) == 40)
    #expect(try profiled("nightly").tries(chain: 40) == 400)
    #expect(try profiled("nightly").tries(chain: .max) == .max)
    for profile in ["local", "pr", "nightly"] {
      let said = try Settings(environment: ["PROPTASTIC_PROFILE": profile, "PROPTASTIC_TRIES": "7"])
      #expect(said.tries(chain: 40) == 7)
    }
  }

  @Test func nightlyRecordsFailuresInTheCorpusUnlessTold() throws {
    #expect(try Settings(environment: ["PROPTASTIC_PROFILE": "nightly"]).corpusRecord)
    #expect(try !Settings(environment: ["PROPTASTIC_PROFILE": "pr"]).corpusRecord)
    let told = ["PROPTASTIC_PROFILE": "nightly", "PROPTASTIC_CORPUS_RECORD": "false"]
    #expect(try !Settings(environment: told).corpusRecord)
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
    #expect(throws: SettingError(seed: "12345")) {
      try Settings(environment: ["PROPTASTIC_SEED": " 12345 "])
    }
    #expect(
      SettingError(seed: "12345").description
        == Seed.refusal(of: "12345", where: "PROPTASTIC_SEED"))
  }

  @Test func eachSettingIsNamedByItsVariable() throws {
    #expect(
      Setting.allCases.map(\.variable) == [
        "PROPTASTIC_SEED", "PROPTASTIC_TRIES", "PROPTASTIC_SHRINK", "PROPTASTIC_DIR",
        "PROPTASTIC_EVENTS", "PROPTASTIC_REPLAY", "PROPTASTIC_CORPUS", "PROPTASTIC_CORPUS_RECORD",
        "PROPTASTIC_COLOR", "PROPTASTIC_NUMBERS",
        "PROPTASTIC_COMMANDS", "PROPTASTIC_AGENT", "PROPTASTIC_EXPLAIN",
        "PROPTASTIC_MUTANT",
        "PROPTASTIC_REDRAWS",
        "PROPTASTIC_MODELS",
        "PROPTASTIC_BUDGET", "PROPTASTIC_FUZZ_KEEP", "PROPTASTIC_TLC", "PROPTASTIC_STATISTICS",
        "PROPTASTIC_CERTAINTY", "PROPTASTIC_INCOMPLETE", "PROPTASTIC_PROFILE",
        "PROPTASTIC_LOG", "PROPTASTIC_CORPUS_MATRIX", "PROPTASTIC_CORPUS_REKEY",
        "PROPTASTIC_MODEL_UNAVAILABLE_SKIP", "PROPTASTIC_TOKENS",
      ])
    #expect(try Settings(environment: ["PROPTASTIC_TLC": "tlc.jar"]).tlc == "tlc.jar")
    #expect(try Settings(environment: [:]).tlc == nil)
  }

  @Test func whatAMeasuringRunSetsIsReadAsSaid() throws {
    let measuring = try Settings(environment: [
      "PROPTASTIC_LOG": " runs.tsv ", "PROPTASTIC_CORPUS_MATRIX": "matrix.tsv",
      "PROPTASTIC_CORPUS_REKEY": "True",
    ])
    #expect(measuring.log == "runs.tsv")
    #expect(measuring.corpusMatrix == "matrix.tsv")
    #expect(measuring.corpusRekey)
    let unset = try Settings(environment: ["PROPTASTIC_CORPUS_REKEY": "yes"])
    #expect(unset.log == nil && unset.corpusMatrix == nil && !unset.corpusRekey)
    #expect(!Settings().corpusRekey)
  }

  @Test func redrawsAreTwentyUnlessSaidAndZeroTurnsThemOff() throws {
    #expect(try Settings(environment: [:]).redraws == 20)
    #expect(Settings().redraws == 20)
    #expect(try Settings(environment: ["PROPTASTIC_REDRAWS": " 0 "]).redraws == 0)
    #expect(
      try Settings(environment: ["PROPTASTIC_REDRAWS": "4294967295"]).redraws == 4_294_967_295)
  }

  @Test(arguments: ["-1", "+5", "ten", "4294967296"])
  func redrawsThatArentAWholeNumberAreRefused(said: String) {
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_REDRAWS is \(said), and takes a whole number: how many times each "
          + "value is drawn afresh, or 0 for none")
    ) {
      try Settings(environment: ["PROPTASTIC_REDRAWS": said])
    }
  }

  @Test func theColourIsOneOfThreeAutoUnlessSaid() throws {
    #expect(try Settings(environment: [:]).color == .auto)
    #expect(try Settings(environment: ["PROPTASTIC_COLOR": " always "]).color == .always)
    #expect(try Settings(environment: ["PROPTASTIC_COLOR": "never"]).color == .never)
    #expect(try Settings(environment: ["PROPTASTIC_COLOR": "auto"]).color == .auto)
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_COLOR is blue, and takes auto, always or never: whether what "
          + "proptastic prints is in colour")
    ) {
      try Settings(environment: ["PROPTASTIC_COLOR": "blue"])
    }
  }

  @Test func theCommandsAnAgentAndAMutantAreReadAsSaid() throws {
    let settings = try Settings(environment: [
      "PROPTASTIC_COMMANDS": "proptastic", "PROPTASTIC_AGENT": "On", "PROPTASTIC_MUTANT": "m1",
    ])
    #expect(settings.commands == "proptastic")
    #expect(settings.agent)
    #expect(settings.mutant == "m1")
    let none = try Settings(environment: [:])
    #expect(none.commands == nil && !none.agent && none.mutant == nil)
    for said in ["1", "true"] {
      #expect(try Settings(environment: ["PROPTASTIC_AGENT": said]).agent)
    }
    #expect(try !Settings(environment: ["PROPTASTIC_AGENT": "yes"]).agent)
  }

  @Test(
    arguments: [
      ("500ms", .milliseconds(500)), ("1999ms", .milliseconds(1_999)), ("2s", .seconds(2)),
      ("1m", .seconds(60)),
      ("1h", .seconds(3_600)), ("0s", .zero), ("2", nil), ("ms", nil), ("-1s", nil),
      ("1d", nil), ("01s", nil), ("9223372036854775807ms", .milliseconds(Int64.max)),
      ("9223372036854775807s", nil), ("18446744073709551615ms", nil),
    ] as [(String, Duration?)])
  func aBudgetIsADurationInAUnit(said: String, budget: Duration?) {
    #expect(Settings.duration(said) == budget)
  }

  // Java's budget takes what `Duration.parse` takes, as these do; where a duration is below zero
  // or past 64 bits of milliseconds, Java's ends a run at once or throws, and Swift's refuses it.
  @Test(
    arguments: [
      ("PT2S", .seconds(2)), ("pt2s", .seconds(2)), ("Pt2s", .seconds(2)),
      ("PT1h", .seconds(3_600)),
      ("PT1M", .seconds(60)), ("PT1M30S", .seconds(90)),
      ("PT0.5S", .milliseconds(500)), ("PT0,5S", .milliseconds(500)),
      ("PT1.123456789S", .nanoseconds(1_123_456_789)), ("PT1.S", .seconds(1)),
      ("PT0.0005S", .microseconds(500)), ("P1D", .seconds(86_400)), ("P1DT1H", .seconds(90_000)),
      ("PT02S", .seconds(2)), ("+PT2S", .seconds(2)), ("PT+2S", .seconds(2)),
      ("-PT-2S", .seconds(2)), ("PT1M-30S", .seconds(30)), ("-PT-0.5S", .milliseconds(500)),
      ("PT1M-0.5S", .milliseconds(59_500)), ("PT0S", .zero), ("-PT0S", .zero),
      ("PT9223372036854775.807S", .milliseconds(Int64.max)),
    ] as [(String, Duration)])
  func aBudgetIsAnISODurationAsJavaReadsIt(said: String, budget: Duration) {
    #expect(Settings.duration(said) == budget)
  }

  @Test(arguments: [
    "PT", "P", "P1DT", "PT1.1234567891S", "PT1H1H", "PT2S1M", "P1W", "P1Y", "PT.5S", "PT 2S",
    "PT1.5M", "T2S", "PT2", "2S", "PT-2S", "-PT2S", "P-1DT2S", "PT-0.5S", "PT9223372036854775.808S",
    "PT9223372036854775808S", "P94368760191893771D", "P-106751991167300DT-2562047788015215H",
    "PT2\u{17F}", "PT\u{FF12}S", "PT2S\u{301}",
  ])
  func anISOBudgetJavaRefusesBelowZeroOrTooLongIsRefused(said: String) {
    #expect(Settings.duration(said) == nil)
  }

  @Test func aBudgetSaidInISOIsReadFromTheEnvironment() throws {
    let said = try Settings(environment: ["PROPTASTIC_BUDGET": " PT1M30S "])
    #expect(said.budget == .seconds(90))
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_BUDGET is PT-2S, and takes a duration: 500ms, 2s, 1m, 1h or PT2S: "
          + "the most time a property may spend trying")
    ) {
      try Settings(environment: ["PROPTASTIC_BUDGET": "PT-2S"])
    }
  }

  @Test func aSearchsBudgetAndKeepAreReadAsSaid() throws {
    let none = try Settings(environment: [:])
    #expect(none.budget == nil && none.fuzzKeep == 1_000)
    let said = try Settings(environment: ["PROPTASTIC_BUDGET": " 2s", "PROPTASTIC_FUZZ_KEEP": "0"])
    #expect(said.budget == .seconds(2) && said.fuzzKeep == 0)
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_BUDGET is soon, and takes a duration: 500ms, 2s, 1m, 1h or PT2S: the "
          + "most time a property may spend trying")
    ) {
      try Settings(environment: ["PROPTASTIC_BUDGET": "soon"])
    }
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_FUZZ_KEEP is -1, and takes a whole number, 0 keeping none: the "
          + "most inputs a search keeps for a property")
    ) {
      try Settings(environment: ["PROPTASTIC_FUZZ_KEEP": "-1"])
    }
  }

  @Test func statisticsAreOffUnlessSaidOn() throws {
    #expect(!(try Settings(environment: [:]).statistics))
    for said in ["1", "true", "On", "TRUE"] {
      #expect(try Settings(environment: ["PROPTASTIC_STATISTICS": said]).statistics)
    }
    #expect(!(try Settings(environment: ["PROPTASTIC_STATISTICS": "off"]).statistics))
  }

  @Test func theCertaintyIsAChanceAboveNoneAndAtMostOneInTwenty() throws {
    #expect(try Settings(environment: [:]).certainty == 1e-9)
    #expect(try Settings(environment: ["PROPTASTIC_CERTAINTY": "0.05"]).certainty == 0.05)
    #expect(try Settings(environment: ["PROPTASTIC_CERTAINTY": " 1e-3 "]).certainty == 0.001)
  }

  @Test(arguments: ["0", "0.051", "-1e-9", "nan", "a billion"])
  func aCertaintyThatIsntSuchAChanceIsRefused(said: String) {
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_CERTAINTY is \(said), and takes a chance above 0 and at most "
          + "0.05: how often a require call may be wrong, such as 1e-9")
    ) {
      try Settings(environment: ["PROPTASTIC_CERTAINTY": said])
    }
  }

  @Test func anIncompleteShareIsReportedUnlessSaidToFail() throws {
    #expect(!(try Settings(environment: [:]).incompleteFails))
    #expect(!(try Settings(environment: ["PROPTASTIC_INCOMPLETE": "report"]).incompleteFails))
    #expect(try Settings(environment: ["PROPTASTIC_INCOMPLETE": "fail"]).incompleteFails)
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_INCOMPLETE is Fail, and takes report or fail: what a property "
          + "does with a share require can't tell")
    ) {
      try Settings(environment: ["PROPTASTIC_INCOMPLETE": "Fail"])
    }
  }
}

/// The settings of a replay token: the one given, and whether every failure prints its own (decision
/// 226).
@Suite struct ReplayTokenSettingsTests {
  @Test func aReplayTokenIsReadWholeAndLeavesTheRestAsItWas() throws {
    let token = "pt1_50f2b393_1_z3"
    let settings = try Settings(environment: ["PROPTASTIC_REPLAY": " \(token) "])
    #expect(settings.token == Token(parsing: token))
    #expect(settings.token != nil && settings.replay)
    #expect(try Settings(environment: ["PROPTASTIC_REPLAY": "true"]).token == nil)
    #expect(try Settings(environment: [:]).token == nil)
    for cut in ["pt1_50f2b39", "pt2_50f2b393_1"] {
      #expect(
        throws: SettingError(
          "proptastic: PROPTASTIC_REPLAY is \(cut), which isn't a whole replay token: copy all of it "
            + "from the failure's replay line, pt1_ and what follows")
      ) { try Settings(environment: ["PROPTASTIC_REPLAY": cut]) }
    }
  }

  @Test func aSearchArmedWinsOverAReplayToken() throws {
    let given = ["PROPTASTIC_REPLAY": "pt1_50f2b393_1"]
    let searching = given.merging(["PROPTASTIC_FUZZ": "A.B/c()"]) { _, new in new }
    #expect(try Settings(environment: searching).token == nil)
    let unarmed = given.merging(["PROPTASTIC_FUZZ": " "]) { _, new in new }
    #expect(try Settings(environment: unarmed).token != nil)
  }

  @Test func tokensArePrintedOnlyWhenAsked() throws {
    for said in ["on", "TRUE", " 1 "] {
      #expect(try Settings(environment: ["PROPTASTIC_TOKENS": said]).tokens, "\(said)")
    }
    for said in ["", "off", "false", "0", "yes"] {
      #expect(try !Settings(environment: ["PROPTASTIC_TOKENS": said]).tokens, "\(said)")
    }
    #expect(try !Settings(environment: [:]).tokens)
    #expect(!Settings().tokens)
  }
}
