import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// TLC for the tests: `PROPTASTIC_TEST_TLC`, the path to its `tla2tools.jar`, run by the `java` of
/// `JAVA_HOME` or the `PATH`. CI sets it, so there these tests always run; elsewhere they run where
/// it's set, and are reported skipped where it isn't. In CI, one that isn't set fails them.
let testTLC = ProcessInfo.processInfo.environment["PROPTASTIC_TEST_TLC"].flatMap { jar in
  jar.isEmpty
    ? nil : TLC(jar: URL(fileURLWithPath: jar), environment: ProcessInfo.processInfo.environment)
}

/// Whether the tests that run TLC run: where it's given, and always in CI.
let tlcRuns = testTLC != nil || ProcessInfo.processInfo.environment["CI"] != nil

/// The spec fixtures' folder.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("Fixtures/models/tla")

@Suite(.enabled(if: tlcRuns, "PROPTASTIC_TEST_TLC names no TLC: sh scripts/tlc.sh <folder>"))
struct RealTLCTests {
  @Test func tlcSaysWhichOfASpecsInvariantsTheCodesStateBreaks() throws {
    let tlc = try #require(testTLC, "CI gives PROPTASTIC_TEST_TLC")
    let invariants = Invariants(
      SpecConfig(SpecFiles(name: "Reserve", directory: fixtures)), tlc: tlc, mutant: false)
    let past: TLAState = [
      "position": .number("110"), "reserved": .number("0"),
      "status": .map([
        .init("A", .text("done")), .init("B", .text("new")), .init("C", .text("new")),
      ]),
    ]
    #expect(
      invariants.said(past, variables: ["last", "position", "reserved", "status"], last: "")
        == [
          "  breaks  invariant Within: position <= Limit, with position = 110, Limit = 100",
          "  keeps   invariant Accounted",
        ])
  }
}
