import Foundation
import Testing

@testable import Proptastic

/// Spec Counter: counts to `Max`, or back to 0, and keeps `Small`.
private let counterModule = #"""
  ---- MODULE Counter ----
  EXTENDS Naturals
  CONSTANT Max
  VARIABLE i
  Init == i = 0
  Increment == i < Max /\ i' = i + 1
  Reset == i' = 0
  Next == Increment \/ Reset
  Small == i <= Max
  ====
  """#

/// The stand-in's program: TLC as it judges a counter spec's steps.
private let counterTLC = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("Fixtures/tlc/counter.awk")

/// Spec Counter's module and config in a package of their own, with no graph beside them: the
/// package's root, and where the graph would go.
private struct Traced {
  let root = scratch()

  init(config: String = "CONSTANT Max = 1000000\nINIT Init\nNEXT Next\nINVARIANT Small\n") throws {
    let folder = root.appendingPathComponent("models/tla")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("// swift-tools-version: 6.2\n".utf8).write(
      to: root.appendingPathComponent("Package.swift"))
    try Data(counterModule.utf8).write(to: folder.appendingPathComponent("Counter.tla"))
    try Data(config.utf8).write(to: folder.appendingPathComponent("Counter.cfg"))
  }

  /// Spec Counter, the state its count `i`.
  var spec: Spec<Int> {
    Proptastic.spec(
      "Counter", graph: root.appendingPathComponent("models/tla/Counter.dot").path,
      variables: { count in ["i": count] }, within: { _ in true })
  }

  /// The place of a `forAll(…)` in the package, which keeps what it saves there.
  var origin: Origin {
    let file = root.appendingPathComponent("Tests/CounterTests/CounterTests.swift")
    return Origin(fileID: "CounterTests/CounterTests.swift", filePath: file.path, line: 12)
  }

  /// The modules TLC was run on, in order, as the stand-in recorded them.
  var runs: [String] {
    let file = root.appendingPathComponent("runs")
    let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    return text.split(separator: "\n").map(String.init)
  }

  /// TLC's stand-in, recording each module it's run on, then running `body`: by default, TLC as it
  /// judges the counter's steps.
  func tlc(_ body: String = "awk -f '\(counterTLC.path)' \"$last.cfg\" \"$last.tla\"") throws
    -> Launch
  {
    let tlc = try standingIn(
      """
      for argument; do last=$argument; done
      echo "$last" >> '\(root.appendingPathComponent("runs").path)'
      \(body)
      """)
    return ["PROPTASTIC_TLC": tlc.jar.path, "JAVA_HOME": standIn.path]
  }
}

/// A counter that increments as `increment` says and resets, as spec Counter's steps do when it
/// adds 1, starting from `start`.
private func counter(start: Int = 0, _ increment: @escaping (inout Int) -> Void) -> Steps<Int> {
  steps { start }
    .step("increment", take: increment)
    .step("reset") { count in count = 0 }
}

/// A counter that increments, by an argument it draws and ignores, to 3, then wraps to 0, which spec
/// Counter doesn't allow; and resets.
private func wrappingBy() -> Steps<Int> {
  steps { 0 }
    .step("increment", integers(Int.self).atLeast(0).atMost(1000)) { count, _ in
      count = count == 3 ? 0 : count + 1
    }
    .step("reset") { count in count = 0 }
}

/// What following `traced`'s spec with `stateful`, seeded `seed`, under `launch`, reported, and what its
/// pass told, kept in `traced`'s package where `keeping`.
private func followed(
  _ stateful: StatefulProperty<Int>, _ traced: Traced, _ launch: Launch, keeping: Bool = false,
  seed: UInt64 = 1
) async -> (said: [String], told: [String]) {
  let said = Heard()
  let told = Heard()
  let reporting = Reporting(say: { text in said.add(text) }, tell: { line in told.add(line) })
  await stateful.seed(seed).follows(
    traced.spec, reporting: reporting, keeping: keeping ? traced.origin : nil, launch: launch)
  return (said.all, told.all)
}

extension Array {
  /// The only element, nil unless there's exactly one.
  var only: Element? { count == 1 ? first : nil }
}

/// What was reported, kept across tries.
private final class Heard: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []
  func add(_ text: String) { lock.withLock { kept.append(text) } }
  var all: [String] { lock.withLock { kept } }
}

/// A spec with no graph is followed by TLC traces (decision 110): TLC, a stand-in for it here,
/// judges each distinct step once the runs are done.
@Suite struct TLCTracesTests {
  @Test func eachDistinctStepGoesToTLCOnceTheRunsAreDone() async throws {
    let traced = try Traced()
    let (said, told) = await followed(
      forAll(counter { count in count += 1 }), traced, try traced.tlc())
    #expect(said.isEmpty)
    let lines = try #require(told.only).split(separator: "\n")
    let claim =
      #/followed spec Counter sha256:[0-9a-f]{8} on 1,000 runs \(TLC traces: (?<steps>[\d,]+) steps, (?<distinct>[\d,]+) distinct\) · actions Increment [\d,]+ · Reset [\d,]+ · left the model 0%/#
    let match = try #require(try claim.wholeMatch(in: String(lines[0])))
    let steps = try #require(Int(match.output.steps.replacing(",", with: "")))
    #expect(try #require(Int(match.output.distinct)) < steps)
    #expect(lines[1].hasPrefix("  how sure: 0 of 1,000 runs failed"))
    #expect(!lines.contains { line in line.contains("weren't checked") })
    #expect(traced.runs == ["CounterTraced"])
  }

  @Test func aStepThatSilentlyDoesNothingFailsAsTheGraphWouldSay() async throws {
    let traced = try Traced()
    let (said, told) = await followed(forAll(counter { _ in }), traced, try traced.tlc())
    #expect(told.isEmpty)
    let failure = try #require(said.only)
    let shown = #/does not follow spec Counter sha256:[0-9a-f]{8} \(TLA\+\)\n/#
    #expect(try shown.prefixMatch(in: failure) != nil)
    #expect(
      failure.contains(
        """
        step 1 is not one spec Counter allows: increment()
          allowed i = 1
          did     i = 0
          differs i 1 → 0
          keeps   invariant Small

        """))
    #expect(failure.contains("  shrunk steps: 1. increment()    ← 0\n"))
    #expect(traced.runs.first == "CounterTraced")
    #expect(traced.runs.last == "CounterStep")
    #expect(traced.runs.filter { module in module == "CounterStep" }.count == 1)
  }

  @Test func aStepFarIntoARunShrinksToTheShortestRunThatTakesIt() async throws {
    let traced = try Traced()
    let wrapping = counter { count in count = count == 3 ? 0 : count + 1 }
    let (said, _) = await followed(forAll(wrapping), traced, try traced.tlc())
    let failure = try #require(said.only)
    #expect(
      failure.contains(
        "\nstep 4 is not one spec Counter allows: increment()\n  allowed i = 4\n  did     i = 0\n"))
    #expect(
      failure.contains(
        "  shrunk steps:\n    1. increment()\n    2. increment()\n    3. increment()\n"
          + "    4. increment()    ← 0\n"))
  }

  @Test func aStepTheSpecDoesntAllowFailsBeforeAnInvariantTheSameStepBreaks() async throws {
    let traced = try Traced()
    let jumping = counter { count in count = count == 3 ? 10 : count + 1 }
      .invariant("under ten") { count in count < 10 }
    let (said, _) = await followed(forAll(jumping), traced, try traced.tlc())
    #expect(
      try #require(said.only).contains(
        "\nstep 4 is not one spec Counter allows: increment()\n  allowed i = 4\n  did     i = 10\n"
      ))
  }

  @Test func aRunMustStartWhereTheSpecStarts() async throws {
    let traced = try Traced()
    let (said, _) = await followed(
      forAll(counter(start: 1) { count in count += 1 }), traced, try traced.tlc())
    #expect(
      try #require(said.only).hasPrefix(
        "the state steps start from, {i=1}, isn't one of spec Counter's initial states\n"))
  }

  @Test func whatTLCCantJudgeIsSaidInPlaceOfThePass() async throws {
    let traced = try Traced()
    let (said, told) = await followed(
      forAll(counter { count in count += 1 }), traced, try traced.tlc("echo 'Error: no Max'"))
    #expect(said == ["proptastic: TLC couldn't judge spec Counter's steps: Error: no Max"])
    #expect(told.isEmpty)
    let broken = counter { count in count += 1 }.invariant("under two") { count in count < 2 }
    let (failed, _) = await followed(forAll(broken), traced, try traced.tlc("echo"))
    #expect(
      failed == [
        "proptastic: TLC couldn't judge spec Counter's steps: it printed no verdict"
      ])
  }

  @Test func aStepAShrinkReachesGoesToTLCWhenItsRunEnds() async throws {
    let traced = try Traced()
    let (said, _) = await followed(forAll(wrappingBy()), traced, try traced.tlc())
    let failure = try #require(said.only)
    #expect(failure.contains("\nstep 4 is not one spec Counter allows: increment(0)\n"))
    #expect(traced.runs.filter { module in module == "CounterTraced" }.count > 1)
  }

  @Test func aStepAShrinkReachesThatTLCCantJudgeFailsSayingWhy() async throws {
    let traced = try Traced()
    // TLC judges the runs' steps, then can't judge those a shrink reaches. From this seed it ends
    // on one of those; from others it goes on to a simpler run, of steps judged already.
    let runs = traced.root.appendingPathComponent("runs").path
    let launch = try traced.tlc(
      "if [ \"$(grep -c Traced '\(runs)')\" -gt 1 ]; then echo 'Error: once'; else awk -f "
        + "'\(counterTLC.path)' \"$last.cfg\" \"$last.tla\"; fi")
    let (said, _) = await followed(forAll(wrappingBy()), traced, launch, seed: 2)
    #expect(
      try #require(said.only).hasPrefix(
        "proptastic: TLC couldn't judge spec Counter's steps: Error: once\n"))
  }

  @Test func whatTLCCantSayOfTheFailedStepIsSaid() async throws {
    let traced = try Traced()
    let launch = try traced.tlc(
      "case $last in *Step) echo 'Error: no step';; *) awk -f '\(counterTLC.path)' \"$last.cfg\" "
        + "\"$last.tla\";; esac")
    let (said, _) = await followed(forAll(counter { _ in }), traced, launch)
    #expect(
      try #require(said.only).contains(
        "allows: increment()\n  did     i = 0\n  TLC said Error: no step\n"))
  }

  @Test func aStepThatFailsOnlyTheFirstTimeIsFlaky() async throws {
    let traced = try Traced()
    let first = Heard()
    let once = counter { count in
      if first.all.isEmpty { first.add("taken") } else { count += 1 }
    }
    let (said, _) = await followed(forAll(once), traced, try traced.tlc())
    #expect(
      try #require(said.only).contains(
        ": a step its runs took failed once they all ran, but no run fails when run again: flaky: "
      ))
  }

  @Test func aPinnedExampleIsJudgedAgainFirst() async throws {
    let traced = try Traced()
    let pinned = forAll(counter { count in count += count == 2 ? 0 : 1 })
      .example(step("increment"), step("increment"), step("increment")).tries(5)
    let (said, told) = await followed(pinned, traced, try traced.tlc())
    #expect(told.isEmpty)
    let failure = try #require(said.only)
    #expect(failure.contains(" failed on example 1 of 1"))
    #expect(failure.contains("step 3 is not one spec Counter allows: increment()\n"))
  }

  @Test func theSavedCounterexampleIsJudgedAgainBeforeTheTries() async throws {
    let traced = try Traced()
    let launch = try traced.tlc()
    let wrapping = forAll(counter { count in count = count == 3 ? 0 : count + 1 })
    let (first, _) = await followed(wrapping, traced, launch, keeping: true)
    #expect(try #require(first.only).contains(" failed after "))
    let (again, told) = await followed(wrapping, traced, launch, keeping: true)
    #expect(told.isEmpty)
    #expect(try #require(again.only).contains(" failed on its saved counterexample "))
  }
}

/// Spec Counter's runs being followed by TLC traces, judged by the stand-in `launch` names.
private func tracing(_ traced: Traced, _ launch: Launch) throws -> SpecTraces<Int> {
  let settings = try Settings(environment: launch.environment)
  let route = try traced.spec.route(
    in: traced.root, settings: settings, environment: launch.environment, unreachable: [])
  return try #require(route as? SpecTraces<Int>)
}

/// The step `name`, drawn, taking nothing.
private func drawn(_ name: String) -> DrawnStep<Int> {
  DrawnStep(kind: 0, said: said(name), taking: .returns { _ in }, name: name, arguments: [])
}

/// The step `name`, with no arguments, as a run took it.
private func took(_ name: String) -> TakenStep {
  TakenStep(writing: { said(name) }, kept: [])
}

/// The step `name`, with no arguments, as a run says it took it.
private func said(_ name: String) -> Said {
  Said(shown: .text(name + "()"), source: .text(name + "()"), raw: .text(name + "()"))
}

/// TLC's stand-in that `launch` names.
private func standIn(_ launch: Launch) -> TLC {
  TLC(
    jar: URL(fileURLWithPath: launch.environment["PROPTASTIC_TLC"] ?? ""),
    environment: launch.environment)
}

/// The steps of spec Counter's runs, followed one at a time, TLC's stand-in judging them.
@Suite struct TracedStepsTests {
  @Test func eachStepGoesToTLCOnceAndOnlyStepsItHasntJudged() async throws {
    let traced = try Traced()
    let following = try tracing(traced, try traced.tlc())
    try following.started(0)
    try following.stepped(1, [took("increment")], drawn("increment"))
    #expect(try following.failedLater() == false)
    #expect(try following.failedLater() == false)
    #expect(traced.runs == ["CounterTraced"])
    #expect(following.judging == nil)
  }

  @Test func whileJudgingAStepTLCHasntJudgedGoesToItWhenTheRunEnds() async throws {
    let traced = try Traced()
    let following = try tracing(traced, try traced.tlc())
    following.judging = following.tlc
    try following.started(0)
    try following.stepped(1, [took("increment")], drawn("increment"))
    try following.ended()
    try following.ended()
    #expect(traced.runs == ["CounterTraced"])
    // A run that ended without its end, as one that failed does, leaves nothing to judge.
    try following.started(0)
    try following.stepped(0, [took("increment")], drawn("increment"))
    try following.started(0)
    try following.ended()
    #expect(traced.runs == ["CounterTraced"])
    try following.stepped(0, [took("increment")], drawn("increment"))
    try following.stepped(0, [took("increment"), took("increment")], drawn("increment"))
    let refused = #expect(throws: Left.self) { try following.ended() }
    #expect(
      refused?.message.hasSuffix("\nstep 1 is not one spec Counter allows: increment()") == true)
  }

  @Test func aStepTLCHasntJudgedFailsBeforeALaterOneItDidntAllow() async throws {
    let traced = try Traced()
    let following = try tracing(traced, try traced.tlc())
    following.judging = following.tlc
    try following.started(0)
    try following.ended()
    let known = #expect(throws: Left.self) {
      try following.stepped(0, [took("increment")], drawn("increment"))
      try following.ended()
    }
    #expect(known?.message.hasSuffix("step 1 is not one spec Counter allows: increment()") == true)
    try following.started(0)
    try following.stepped(7, [took("increment")], drawn("increment"))
    try following.stepped(0, [took("increment"), took("reset")], drawn("reset"))
    let first = #expect(throws: Left.self) {
      try following.stepped(
        0, [took("increment"), took("reset"), took("increment")], drawn("increment"))
    }
    #expect(first?.message.hasSuffix("step 1 is not one spec Counter allows: increment()") == true)
    #expect(first?.through?.taken.count == 1)
  }

  @Test func tlcJudgesWhatStepsItCanAndSaysWhyItCantTheRest() async throws {
    let traced = try Traced()
    let tlc = standIn(try traced.tlc())
    let spec = try counterSpec(traced)
    let steps = TracedSteps()
    let zero = steps.state(["i": .number("0")])
    let odd = steps.state(["i": .other("null")])
    let judging = TLCTraces(spec: spec)
    #expect(try judging.judged(by: tlc, steps, [.start(zero)]) == [.start(zero): .taken])
    #expect(throws: ModelFailure.self) { try judging.judged(by: tlc, steps, [.start(odd)]) }
    let nowhere = TLC(
      jar: URL(fileURLWithPath: "/nowhere.jar"), environment: ["JAVA_HOME": "/nowhere"])
    #expect(throws: ModelFailure.self) { try judging.judged(by: nowhere, steps, [.start(zero)]) }
  }

  @Test func tlcSaysWhatAFailedStepAllowedOrWhyItCant() async throws {
    let traced = try Traced()
    let spec = try counterSpec(traced)
    let tlc = standIn(try traced.tlc())
    let invariants = Invariants(spec.config, tlc: tlc, mutant: false)
    let increment = TLA.seq([.text("Increment")])
    let zero: TLAState = ["i": .number("0")]
    let saying = { (tlc: TLC) in TracedStep(spec: spec, invariants: invariants, tlc: tlc) }
    #expect(
      saying(tlc).of(zero, increment, zero)
        == TracedStep.Said(
          allowed: [["i": .number("1")]], invariants: ["  keeps   invariant Small"]))
    #expect(saying(tlc).of(zero, increment, ["i": .other("null")]).allowed == nil)
    let nowhere = TLC(
      jar: URL(fileURLWithPath: "/nowhere.jar"), environment: ["JAVA_HOME": "/nowhere"])
    #expect(saying(nowhere).of(zero, increment, zero).allowed == nil)
    #expect(
      saying(standIn(try traced.tlc("echo"))).of(zero, increment, zero)
        == TracedStep.Said(allowed: nil, invariants: ["  TLC said nothing of the step"]))
    let finished = try traced.tlc("echo 'Model checking completed. No error has been found.'")
    #expect(
      saying(standIn(finished)).of(zero, increment, zero)
        == TracedStep.Said(allowed: nil, invariants: ["  TLC said nothing of them"]))
  }
}

/// Spec Counter in `traced`'s package, as TLC judges it.
private func counterSpec(_ traced: Traced) throws -> TracedSpec {
  try TracedSpec(
    SpecFiles(name: "Counter", directory: traced.root.appendingPathComponent("models/tla")),
    module: counterModule)
}
