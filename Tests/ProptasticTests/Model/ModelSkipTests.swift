import Foundation
import Testing

@testable import Proptastic

/// What following a model reported: what it said, the lines that skipped the test, and how many
/// tries it made.
private struct Followed {
  let said: [String]
  let skipped: [String]
  let tries: Int
}

/// What following a model that `starting` starts reported, its settings read from `environment`
/// and its files kept by `origin`, if any.
private func followed(
  _ environment: [String: String], keeping origin: Origin? = nil,
  starting: (Settings) throws(ModelFailure) -> ModelSession
) async -> Followed {
  let said = Seen()
  let skipped = Seen()
  let tries = Seen()
  var reporting = Reporting { text in said.add(text) }
  reporting.skip = { line in skipped.add(line) }
  await forAll(Digits()).seed(0x5eed).tries(20).follows(
    reporting: reporting, keeping: origin, launch: Launch(environment: environment),
    starting: starting
  ) { digit in
    tries.add("\(digit)")
    return digit
  }
  return Followed(said: said.all, skipped: skipped.all, tries: tries.all.count)
}

/// `model` started in the package at `root`, its models in `root/models`: one that isn't built
/// there can't start, and starts no process trying.
private func starting(
  _ model: Model, in root: URL
) -> (Settings) throws(ModelFailure) -> ModelSession {
  { _ throws(ModelFailure) in
    try model.started(in: root, models: root.appendingPathComponent("models"))
  }
}

/// The Lake project `lean(…)` models are found in, in the package at `root`.
private func project(in root: URL) -> String {
  root.appendingPathComponent("models/lean").standardizedFileURL.path
}

/// What following `Desk`, unbuilt in the package at `root`, fails with where it isn't skipped.
private func unbuiltDesk(in root: URL) -> String {
  let folder = project(in: root)
  return "proptastic: couldn't start the model \(folder)/.lake/build/bin/desk (no such program): "
    + "run `lake build` in \(folder)"
}

/// A property whose Lean model can't start skips its test where
/// `PROPTASTIC_MODEL_UNAVAILABLE_SKIP` is on, its default off `CI` (decision 179), and fails as
/// before where it's off; a `command(…)` that can't start fails either way.
@Suite struct ModelSkipTests {
  @Test func anUnbuiltLeanModelSkipsTheTestNamingItAndLakeBuild() async throws {
    let package = try Package()
    let folder = project(in: package.root)
    let run = await followed(
      [:], keeping: package.origin, starting: starting(lean("TradingDesk"), in: package.root))
    #expect(run.said.isEmpty)
    #expect(
      run.skipped == [
        "proptastic: anUnbuiltLeanModelSkipsTheTestNamingItAndLakeBuild() skipped: couldn't start "
          + "the Lean model TradingDesk, \(folder)/.lake/build/bin/trading-desk: run `lake build` "
          + "in \(folder), or set PROPTASTIC_MODEL_UNAVAILABLE_SKIP=off to fail instead"
      ])
    #expect(run.tries == 0)
    #expect(package.events.isEmpty)
  }

  @Test func aLeanModelByItsProjectIsNamedByItsExecutable() async {
    let root = scratch()
    let model = lean("models/lean", "trading-desk")
    let run = await followed([:], starting: starting(model, in: root))
    #expect(run.skipped.only?.contains(" the Lean model trading-desk, ") == true)
  }

  @Test func offAnUnbuiltLeanModelFailsAsBefore() async {
    let root = scratch()
    let run = await followed(
      ["PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "off"], starting: starting(lean("Desk"), in: root))
    #expect(run.said == [unbuiltDesk(in: root)])
    #expect(run.skipped.isEmpty)
    #expect(run.tries == 0)
  }

  @Test func underCIAnUnbuiltLeanModelFailsUnlessTheSwitchSaysOn() async {
    let root = scratch()
    let unbuilt = starting(lean("Desk"), in: root)
    let failed = await followed(["CI": "true"], starting: unbuilt)
    #expect(failed.said == [unbuiltDesk(in: root)])
    #expect(failed.skipped.isEmpty)
    let chosen = await followed(
      ["CI": "true", "PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "on"], starting: unbuilt)
    #expect(chosen.said.isEmpty)
    #expect(chosen.skipped.count == 1)
  }

  @Test func aCommandThatCantStartFailsEvenWhereLeanSkips() async {
    let root = scratch()
    let run = await followed(
      ["PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "on"],
      starting: starting(command("./no-model"), in: root))
    #expect(run.said == ["proptastic: couldn't start the model ./no-model (no such program)"])
    #expect(run.skipped.isEmpty)
  }

  @Test func aSwitchThatSaysAnythingElseIsRefused() async {
    let root = scratch()
    let run = await followed(
      ["PROPTASTIC_MODEL_UNAVAILABLE_SKIP": "yes"], starting: starting(lean("Desk"), in: root))
    #expect(
      run.said == [
        "proptastic: PROPTASTIC_MODEL_UNAVAILABLE_SKIP is yes, and takes on or off: whether a "
          + "property whose Lean model can't start is skipped"
      ])
    #expect(run.skipped.isEmpty)
  }

  /// With no test running to skip, as in a task the test detached, the property fails as it
  /// would where nothing skips it.
  @Test func withNoTestRunningAnUnbuiltLeanModelFails() async {
    let root = scratch()
    let run = await Task.detached {
      await followed([:], starting: starting(lean("Desk"), in: root))
    }.value
    #expect(run.said == [unbuiltDesk(in: root)])
    #expect(run.skipped.isEmpty)
  }

  /// Swift Testing's own skip: from Swift 6.3, the test cancelled, which the run reports as
  /// skipped, so this test is reported skipped too, having checked first; on 6.2, a known issue
  /// saying the line, so the test passes with it shown. Each issue is seen and passed on, so one
  /// that isn't known fails this test.
  @Test func aSkipUnderSwiftTestingIsItsOwn() async throws {
    let test = try #require(Test.current)
    let issues = Seen()
    let seen = IssueHandlingTrait.compactMapIssues { issue in
      issues.add(issue.comments.map(\.rawValue).joined(separator: "\n"))
      return issue
    }
    let origin = Origin(fileID: "SumTests/SumTests.swift", filePath: "/p/SumTests.swift", line: 9)
    try await seen.provideScope(for: test, testCase: Test.Case.current) {
      ModelSkip.skip("proptastic: sum() skipped: …", at: origin)
    }
    #if compiler(>=6.3)
      #expect(issues.all.isEmpty)
      #expect(Task.isCancelled)
    #else
      #expect(issues.all == ["proptastic: sum() skipped: …"])
      #expect(!Task.isCancelled)
    #endif
  }

  /// Where no Swift Testing test is running, as under XCTest, whose skip is an error the test's
  /// method throws, the line is the test's output, and the test passes with it shown.
  @Test func aSkipWithNoSwiftTestingTestIsTheTestsOutput() async {
    let told = Seen()
    let origin = Origin(fileID: "SumTests/SumTests.swift", filePath: "/p/SumTests.swift", line: 9)
    await Task.detached {
      ModelSkip.skip("proptastic: sum() skipped: …", at: origin) { line in told.add(line) }
    }.value
    #expect(told.all == ["proptastic: sum() skipped: …"])
  }
}
