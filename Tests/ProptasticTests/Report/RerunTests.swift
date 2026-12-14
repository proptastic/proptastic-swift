import Testing

@testable import Proptastic

/// SwiftPM's launch of a test process, as it hands Swift Testing its library.
let underSwiftPM: [String] = [
  "/w/.build/debug/proptasticPackageTests.xctest", "--testing-library", "swift-testing",
]

/// The running test's id, named `names` as Swift Testing writes them, in a suite or not.
func testID(_ names: String...) throws -> Tested.Identity {
  var test = Tested.Identity(try #require(Test.current).id)
  test.nameComponents = names
  return test
}

/// The rerun line for `names`' test from 0x5eed, launched with `environment` and `arguments`.
func rerun(
  _ test: Tested.Identity, _ environment: [String: String] = [:], arguments: [String] = underSwiftPM
) -> String? {
  let launch = Launch(environment: environment, arguments: arguments)
  return Rerun.line(test, seed: Seed(0x5eed), launch: launch, commands: environment["commands"])
}

@Suite struct RerunTests {
  @Test func underSwiftPMItFiltersTheOneTestAnchoredAtItsName() throws {
    #expect(
      rerun(try testID("Ledger", "keepsBalance()"))
        == #"PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.Ledger/keepsBalance\('"#)
    #expect(
      rerun(try testID("Outer", "Inner", "labelled(amount:)"))
        == #"PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.Outer/Inner/labelled\('"#)
    #expect(
      rerun(try testID("top()"))
        == #"PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.top\('"#)
  }

  @Test func aNameARegexWouldReadIsEscapedAndAQuoteClosedAndOpened() throws {
    #expect(
      Rerun.filter(try testID("S", "a+b*c?[d]{e}^$|\\ it's()"))
        == #"ProptasticTests.S/a\+b\*c\?\[d\]\{e\}\^\$\|\\ it's\("#)
    #expect(
      rerun(try testID("it's()"))
        == #"PROPTASTIC_SEED=0x5eed swift test --filter 'ProptasticTests.it'\''s\('"#)
  }

  @Test func theSettingsThatShapedTheRunFollowTheSeedInOrder() throws {
    let shaped = [
      "PROPTASTIC_INCOMPLETE": "fail", "PROPTASTIC_CERTAINTY": "1E-9",
      "PROPTASTIC_PROFILE": " Nightly ", "PROPTASTIC_TRIES": "20000", "PROPTASTIC_SHRINK": "false",
      "PROPTASTIC_BUDGET": "2s",
    ]
    #expect(
      rerun(try testID("t()"), shaped)
        == "PROPTASTIC_SEED=0x5eed PROPTASTIC_TRIES=20000 PROPTASTIC_PROFILE=nightly "
        + "PROPTASTIC_CERTAINTY=1E-9 PROPTASTIC_INCOMPLETE=fail swift test --filter "
        + #"'ProptasticTests.t\('"#)
    #expect(
      rerun(try testID("t()"), ["PROPTASTIC_TRIES": " ", "PROPTASTIC_CERTAINTY": "1 in 9"])
        == #"PROPTASTIC_SEED=0x5eed PROPTASTIC_CERTAINTY='1 in 9' swift test --filter 'ProptasticTests.t\('"#
    )
  }

  @Test func underXcodebuildEverySettingIsTestRunners() throws {
    let xcode = [
      "XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration", "PROPTASTIC_TRIES": "9",
    ]
    #expect(
      rerun(try testID("Ledger", "keepsBalance()"), xcode, arguments: ["/x/xctest"])
        == "TEST_RUNNER_PROPTASTIC_SEED=0x5eed TEST_RUNNER_PROPTASTIC_TRIES=9 xcodebuild test … "
        + "-only-testing:'ProptasticTests/Ledger/keepsBalance()'")
  }

  @Test func theCLIsLineTakesTheTriesAndProfileAsOptions() throws {
    let cli = [
      "commands": "proptastic", "PROPTASTIC_TRIES": "20000", "PROPTASTIC_PROFILE": "pr",
      "PROPTASTIC_CERTAINTY": "0.001",
    ]
    #expect(
      rerun(try testID("Ledger", "keepsBalance()"), cli, arguments: [])
        == "PROPTASTIC_CERTAINTY=0.001 proptastic run --only='ProptasticTests.Ledger/keepsBalance()' "
        + "--seed=0x5eed --tries=20000 --profile=pr")
  }

  @Test func whereTheHostCantBeToldThereIsNoLine() throws {
    #expect(rerun(try testID("t()"), arguments: ["/x/runner"]) == nil)
    #expect(
      rerun(try testID("t()"), ["commands": "./gradlew x -Pproptastic."], arguments: []) == nil)
  }

  @Test func aValueTheShellReadsAsTypedIsLeftAsItIs() {
    #expect(Rerun.shell("aZ09._+-") == "aZ09._+-")
    #expect(Rerun.shell("a b") == "'a b'")
    #expect(Rerun.shell("é") == "'é'")
    #expect(Rerun.shell("a/b") == "'a/b'")
  }
}
