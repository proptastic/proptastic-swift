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

/// What following `spec` with `stateful`, seeded 1, reported, and what its pass told, with the real
/// TLC judging its steps.
private func followed<S>(_ stateful: StatefulProperty<S>, _ spec: Spec<S>) async throws -> (
  said: [String], told: [String]
) {
  let jar = try #require(ProcessInfo.processInfo.environment["PROPTASTIC_TEST_TLC"])
  var environment = ProcessInfo.processInfo.environment
  environment["PROPTASTIC_TLC"] = jar
  let said = Recorded()
  let told = Recorded()
  let reporting = Reporting(say: { text in said.add(text) }, tell: { line in told.add(line) })
  await stateful.seed(1).follows(
    spec, reporting: reporting, launch: Launch(environment: environment))
  return (said.all, told.all)
}

/// What was reported, kept across tries.
private final class Recorded: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []
  func add(_ text: String) { lock.withLock { kept.append(text) } }
  var all: [String] { lock.withLock { kept } }
}

/// Spec BigCounter, which counts to a million, too many states for a graph, the state its count.
private func bigCounter() -> Spec<Int> {
  spec(
    "BigCounter", graph: fixtures.appendingPathComponent("BigCounter.dot").path,
    variables: { (count: Int) in ["i": count] }, within: { _ in true })
}

/// A counter that increments as `increment` says, and resets.
private func counting(_ increment: @escaping (inout Int) -> Void) -> Steps<Int> {
  steps { 0 }.step("increment", take: increment).step("reset") { count in count = 0 }
}

/// Spec Switches: switches by name, each on or off, flipped one at a time.
private let switchesModule = #"""
  ---- MODULE Switches ----
  CONSTANT Names
  VARIABLE on
  Init == on = [n \in Names |-> FALSE]
  Flip(n) == on' = [on EXCEPT ![n] = ~on[n]]
  Next == \E n \in Names : Flip(n)
  ====
  """#

/// The states of switches, on or off by name.
private struct Switches: Encodable {
  let on: [String: Bool]
}

/// A spec past what a graph holds is followed by TLC traces (decision 110), TLC judging each
/// distinct step once the runs are done.
@Suite(.enabled(if: tlcRuns, "PROPTASTIC_TEST_TLC names no TLC: sh scripts/tlc.sh <folder>"))
struct RealTLCTracesTests {
  @Test func aSpecWithNoGraphIsFollowedByTLCTraces() async throws {
    let (said, told) = try await followed(forAll(counting { count in count += 1 }), bigCounter())
    #expect(said.isEmpty)
    let lines = try #require(told.only).split(separator: "\n")
    let claim =
      #/followed spec BigCounter sha256:[0-9a-f]{8} on 1,000 runs \(TLC traces: (?<steps>[\d,]+) steps, (?<distinct>[\d,]+) distinct\) · actions Increment [\d,]+ · Reset [\d,]+ · left the model 0%/#
    let match = try #require(try claim.wholeMatch(in: String(lines[0])))
    let steps = try #require(Int(match.output.steps.replacing(",", with: "")))
    #expect(try #require(Int(match.output.distinct)) < steps)
    #expect(lines[1].hasPrefix("  how sure: 0 of 1,000 runs failed"))
  }

  @Test func aStepThatSilentlyDoesNothingFailsAsTheGraphWouldSay() async throws {
    let (said, told) = try await followed(forAll(counting { _ in }), bigCounter())
    #expect(told.isEmpty)
    #expect(
      try #require(said.only).contains(
        """
        step 1 is not one spec BigCounter allows: increment()
          allowed i = 1
          did     i = 0
          differs i 1 → 0

        """))
  }

  @Test func aStepFarIntoARunShrinksToTheShortestRunThatTakesIt() async throws {
    let wrapping = counting { count in count = count == 3 ? 0 : count + 1 }
    let (said, _) = try await followed(forAll(wrapping), bigCounter())
    let failure = try #require(said.only)
    #expect(
      failure.contains(
        "\nstep 4 is not one spec BigCounter allows: increment()\n  allowed i = 4\n  did     i = 0\n"
      ))
  }

  @Test func stepsWithArgumentsAreJudgedByTheActionTheyName() async throws {
    let folder = scratch()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(switchesModule.utf8).write(to: folder.appendingPathComponent("Switches.tla"))
    try Data("CONSTANT Names = {A, B}\nINIT Init\nNEXT Next\n".utf8).write(
      to: folder.appendingPathComponent("Switches.cfg"))
    let switches = spec(
      "Switches", graph: folder.appendingPathComponent("Switches.dot").path,
      variables: { (on: [String: Bool]) in Switches(on: on) }, within: { _ in true })
    let flipping = steps { ["A": false, "B": false] }
      .step("flip", elements("A", "B")) { on, name in
        on[name]?.toggle()
        if name == "B" { on["A"]?.toggle() }
      }
    let (said, _) = try await followed(forAll(flipping), switches)
    #expect(
      try #require(said.only).contains(
        """

        step 1 is not one spec Switches allows: flip("B")
          allowed on = {A=false, B=true}
          did     on = {A=true, B=true}

        """))
  }
}
