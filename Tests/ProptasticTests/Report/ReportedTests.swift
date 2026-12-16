import Foundation
import Testing

@testable import Proptastic

/// A word of up to three letters, each `a` to `c` or a right-to-left override.
struct Words: Domain {
  func draw(_ source: Source) -> String {
    let letters: [Character] = ["a", "b", "c", "\u{202e}"]
    return String((0..<source.choice(3)).map { _ in letters[Int(source.choice(3))] })
  }
}

/// What `property` reports, launched under SwiftPM with `environment`, its files kept in
/// `package` where there is one.
func reportedUnderSwiftPM<each Value>(
  _ property: Property<repeat each Value>, _ environment: [String: String],
  in package: Package? = nil, _ body: @escaping (repeat each Value) throws -> Void
) async -> [String] {
  await reported { reporting in
    let launch = Launch(environment: environment, arguments: underSwiftPM)
    await property.check(reporting: reporting, keeping: package?.origin, launch: launch, body)
  }
}

@Suite struct ReportedTests {
  @Test func aFailureUnderSwiftPMEndsWithTheLineThatRunsItAgain() async throws {
    let environment = ["PROPTASTIC_SEED": "0x5eed", "PROPTASTIC_TRIES": "50"]
    let issues = await reportedUnderSwiftPM(forAll(Digits()), environment) { digit in
      #expect(digit < 5)
    }
    let lines = try #require(issues.only).split(separator: "\n", omittingEmptySubsequences: false)
    #expect(lines.count == 6)
    #expect(lines[0] == "Expectation failed: (digit → 5) < 5")
    #expect(
      lines[2].hasPrefix("aFailureUnderSwiftPMEndsWithTheLineThatRunsItAgain() failed after "))
    #expect(lines[2].hasSuffix(" (seed 0x5eed)"))
    #expect(lines[3] == "  shrunk counterexample: 5")
    #expect(lines[4] == "                 pin it: .example(5 as UInt64)")
    #expect(
      lines[5] == "                  rerun: PROPTASTIC_SEED=0x5eed PROPTASTIC_TRIES=50 swift test "
        + "--filter 'ProptasticTests.ReportedTests/aFailureUnderSwiftPMEndsWithTheLineThatRunsItAgain\\('"
    )
  }

  /// As Java's and Rust's: the line to use is the test's own rerun line, with the seed meant
  /// and the settings that shaped the run.
  @Test func aBadSeedIsRefusedWithItsRerunLine() async throws {
    let environment = ["PROPTASTIC_SEED": "12345", "PROPTASTIC_TRIES": "50"]
    let issues = await reportedUnderSwiftPM(forAll(Digits()), environment) { _ in }
    #expect(
      try #require(issues.only) == """
        proptastic: PROPTASTIC_SEED is 12345, which isn't a seed. Seeds are 0x and hex digits, \
        as failures print them.
          PROPTASTIC_SEED=0x12345 PROPTASTIC_TRIES=50 swift test --filter \
        'ProptasticTests.ReportedTests/aBadSeedIsRefusedWithItsRerunLine\\('
          (or 0x3039, if 12345 was decimal)
        """)
    let cli = ["PROPTASTIC_SEED": "5EED", "PROPTASTIC_COMMANDS": " proptastic "]
    let refused = await reportedUnderSwiftPM(forAll(Digits()), cli) { _ in }
    #expect(
      try #require(refused.only).hasSuffix(
        "\n  proptastic run --only='ProptasticTests.ReportedTests/"
          + "aBadSeedIsRefusedWithItsRerunLine()' --seed=0x5eed"))
    let elsewhere = await reported { reporting in
      let launch = Launch(environment: ["PROPTASTIC_SEED": "5EED"], arguments: [])
      await forAll(Digits()).check(reporting: reporting, launch: launch) { _ in }
    }
    #expect(try #require(elsewhere.only).hasSuffix("\n  PROPTASTIC_SEED=0x5eed"))
    let tries = await reportedUnderSwiftPM(forAll(Digits()), ["PROPTASTIC_TRIES": "x"]) { _ in }
    #expect(tries == ["proptastic: PROPTASTIC_TRIES is x, which isn't a whole number of tries."])
  }

  @Test func aChainThatFixesItsSeedOrAnExampleHasNoRerunLine() async throws {
    let seeded = await reportedUnderSwiftPM(forAll(Digits()).seed(0x5eed), [:]) { digit in
      #expect(digit < 5)
    }
    #expect(!(try #require(seeded.only)).contains("rerun:"))
    let pinned = await reportedUnderSwiftPM(forAll(Digits()).example(7), [:]) { digit in
      #expect(digit < 5)
    }
    #expect(!(try #require(pinned.only)).contains("rerun:"))
  }

  @Test func aDrawnStringIsQuotedWithWhatCantBeSeenEscaped() async throws {
    let issues = await reportedUnderSwiftPM(forAll(Words()).seed(0x5eed), [:]) { word in
      #expect(!word.contains("\u{202e}"))
    }
    #expect(
      try #require(issues.only).hasSuffix(
        #"  shrunk counterexample: "\u{202e}"\#n                 pin it: .example("\u{202e}")"#))
  }

  @Test func withColourOnTheReportIsPaintedAndTheMessageLeft() async throws {
    let environment = ["PROPTASTIC_SEED": "0x5eed", "PROPTASTIC_COLOR": "always"]
    let issues = await reportedUnderSwiftPM(forAll(Digits()), environment) { digit in
      #expect(digit < 5)
    }
    let issue = try #require(issues.only)
    #expect(issue.hasPrefix("Expectation failed: (digit → 5) < 5\n\n\u{1b}[1mwithColour"))
    #expect(issue.contains("  \u{1b}[2mshrunk counterexample:\u{1b}[0m \u{1b}[1m5\u{1b}[0m\n"))
    #expect(stripped(issue).contains("(seed 0x5eed)\n  shrunk counterexample: 5\n"))
  }

  @Test func autoColoursWhereTheTerminalIsNamedAndAMutantsRunStaysPlain() async throws {
    let terminal = ["PROPTASTIC_SEED": "0x5eed", "TERM": "xterm"]
    let fails = { (digit: UInt64) in #expect(digit < 5) }
    let painted = await reportedUnderSwiftPM(forAll(Digits()), terminal, fails)
    #expect(try #require(painted.only).contains("\u{1b}[1;31mfailed\u{1b}[0m"))
    for reader in ["PROPTASTIC_MUTANT", "PROPTASTIC_AGENT"] {
      let plain = await reportedUnderSwiftPM(
        forAll(Digits()), terminal.merging([reader: "1"]) { _, said in said }, fails)
      #expect(!(try #require(plain.only)).contains("\u{1b}["), "\(reader)")
    }
  }

  @Test func aNarrowTerminalStacksTheFacts() async throws {
    let environment = ["PROPTASTIC_SEED": "0x5eed", "COLUMNS": "40"]
    let long = Digits().map { digit in String(repeating: "x", count: 20) + "\(digit)" }
    let issues = await reportedUnderSwiftPM(forAll(long), environment) { text in
      #expect(!text.hasSuffix("9"))
    }
    #expect(
      try #require(issues.only).hasSuffix(
        "  shrunk counterexample:\n    \"xxxxxxxxxxxxxxxxxxxx9\"\n  pin it:\n"
          + "    .example(\"xxxxxxxxxxxxxxxxxxxx9\")\n  rerun:\n    PROPTASTIC_SEED=0x5eed "
          + #"swift test --filter 'ProptasticTests.ReportedTests/aNarrowTerminalStacksTheFacts\('"#)
    )
  }

  @Test func theEventKeepsTheRerunLineAndThePlainReport() async throws {
    let package = try Package()
    let environment = ["PROPTASTIC_SEED": "0x5eed", "PROPTASTIC_COLOR": "always"]
    _ = await reportedUnderSwiftPM(forAll(Digits()), environment, in: package) { digit in
      #expect(digit < 5)
    }
    let failed = try package.event()
    let rerun = try #require(failed["rerun"] as? String)
    #expect(rerun.hasPrefix("PROPTASTIC_SEED=0x5eed swift test --filter "))
    let rendered = try #require(failed["rendered"] as? String)
    #expect(!rendered.contains("\u{1b}["))
    #expect(
      rendered.hasSuffix(
        "  shrunk counterexample: 5\n                 pin it: .example(5 as UInt64)\n"
          + "                  rerun: \(rerun)"))
  }
}
