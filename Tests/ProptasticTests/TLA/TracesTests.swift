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

/// Spec `name`'s module `module` and config `config` in a folder of their own, with no graph: the
/// graph's path, where it would go.
func ungraphed(
  _ name: String = "Counter", _ module: String = counterModule,
  config: String = "CONSTANT Max = 1000000\nINIT Init\nNEXT Next\nINVARIANT Small\n"
) throws -> String {
  let folder = scratch()
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try Data(module.utf8).write(to: folder.appendingPathComponent(name + ".tla"))
  try Data(config.utf8).write(to: folder.appendingPathComponent(name + ".cfg"))
  return folder.appendingPathComponent(name + ".dot").path
}

/// A counter that increments by `by` and resets, as spec Counter's steps do when `by` is 1.
private func counter(by: Int = 1) -> Steps<Int> {
  steps { 0 }
    .step("increment") { count in count += by }
    .step("reset") { count in count = 0 }
}

/// Spec Counter, its graph's path `graph`, the state its count `i`.
private func counted(_ graph: String) -> Spec<Int> {
  spec("Counter", graph: graph, variables: { count in ["i": count] }, within: { _ in true })
}

/// What following `spec` with `stateful`, seeded 0x5eed, reported, and what its pass told, its
/// files kept by `origin`, if any.
private func followed(
  _ stateful: StatefulProperty<Int>, _ spec: Spec<Int>, keeping origin: Origin? = nil
) async -> (said: [String], told: [String]) {
  let told = Seen()
  let said = await reported { reporting in
    var telling = reporting
    telling.tell = { line in told.add(line) }
    await stateful.seed(0x5eed).follows(spec, reporting: telling, keeping: origin)
  }
  return (said, told.all)
}

/// The step `name` drawn with `arguments`, taking nothing.
private func drawn(_ name: String, _ arguments: [Any] = []) -> DrawnStep<Int> {
  DrawnStep(
    kind: 0, said: said(name, arguments), taking: .returns { _ in }, name: name,
    arguments: arguments)
}

/// Spec Counter's runs being followed by TLC traces, none set to judge them.
private func tracing(_ graph: String) throws -> SpecTraces<Int> {
  let route = try counted(graph).route(
    in: URL(fileURLWithPath: "/"), settings: Settings(), environment: [:], unreachable: [])
  return try #require(route as? SpecTraces<Int>)
}

@Suite struct TracesTests {
  @Test func withoutAGraphTheStepsAreKeptAndWithoutTLCThePassSaysTheyWerentChecked() async throws {
    let (said, told) = await followed(forAll(counter()).tries(20), counted(try ungraphed()))
    #expect(said.isEmpty)
    let lines = try #require(told.only).split(separator: "\n")
    let claim =
      #/followed spec Counter sha256:[0-9a-f]{8} on 20 runs \(TLC traces: (?<steps>[\d,]+) steps, (?<distinct>[\d,]+) distinct\) · actions Increment [\d,]+ · Reset [\d,]+ · left the model 0%/#
    let match = try #require(try claim.wholeMatch(in: String(lines[0])))
    #expect(try #require(Int(match.output.distinct)) < (try #require(Int(match.output.steps))))
    #expect(lines[1].hasPrefix("  how sure: 0 of 20 runs failed"))
    #expect(lines.last == "! the steps weren't checked: set PROPTASTIC_TLC to TLC's tla2tools.jar")
  }

  @Test func explainedAClaimSaysItsLongForm() throws {
    let claim = try tracing(try ungraphed()).claim(random: 5, pointed: Pointed(), explain: true)
    #expect(claim.contains("\n    the runs: 5, drawn at random, each a whole sequence of steps,"))
    let short = try tracing(try ungraphed()).claim(random: 5, pointed: Pointed(), explain: false)
    #expect(!short.contains("the runs:"))
  }

  @Test func aPasssEventSaysHowSureItIsOfItsRunsAsItsLineDoes() async throws {
    let package = try Package()
    let (said, told) = await followed(
      forAll(counter()).tries(30), counted(try ungraphed()), keeping: package.origin)
    #expect(said.isEmpty)
    let sure = try #require(try SaidSure(try package.event()))
    #expect(sure == .of(30, "runs"))
    #expect(try #require(told.only).split(separator: "\n")[1] == sure.line)
  }

  @Test func theStateMustGiveEverySpecVariableAndOnlyThose() async throws {
    let graph = try ungraphed()
    let none = spec(
      "Counter", graph: graph, variables: { (count: Int) in ["j": count] }, within: { _ in true })
    let (missing, _) = await followed(forAll(counter()), none)
    #expect(
      try #require(missing.only).hasPrefix(
        "proptastic: spec Counter has no graph, so TLC judges each step from the whole state, and "
          + "the state doesn't give its variable i\n"))
    let more = spec(
      "Counter", graph: graph, variables: { (count: Int) in ["i": count, "j": count] },
      within: { _ in true })
    let (extra, _) = await followed(forAll(counter()), more)
    #expect(try #require(extra.only).contains(", and j isn't one of its variables\n"))
    let odd = spec(
      "Counter", graph: graph, variables: { (count: Int) in [count] }, within: { _ in true })
    let (unwritten, _) = await followed(forAll(counter()), odd)
    #expect(try #require(unwritten.only).hasPrefix("proptastic: spec(…)'s variables are a struct"))
  }

  @Test func anActionThatNeverComesUpStillFails() async throws {
    let rising = steps { 0 }.step("increment") { count in count += 1 }
    let (said, _) = await followed(forAll(rising), counted(try ungraphed()))
    #expect(
      try #require(said.only).hasPrefix(
        "spec Counter's action Reset never came up in 1,000 runs (seed 0x5eed), so following it"))
  }

  @Test func anUnreachableActionTheSpecHasntIsRefused() async throws {
    let (said, _) = await followed(
      forAll(counter()).unreachable("Expire", "no clock"), counted(try ungraphed()))
    #expect(said == ["proptastic: spec Counter has no action Expire: it has Increment, Reset"])
  }

  @Test func aSpecThatCantBeFollowedIsRefused() async throws {
    let graph = try ungraphed(config: "SPECIFICATION Spec\n")
    let (said, _) = await followed(forAll(counter()), counted(graph))
    let module = URL(fileURLWithPath: graph).deletingPathExtension().path + ".tla"
    #expect(
      said == [
        "proptastic: \(module) can't be followed: the config names a SPECIFICATION: name its INIT "
          + "and NEXT instead, which proptastic can add a history variable to"
      ])
  }

  @Test func withoutItsConfigASpecIsFollowedByItsGraph() async throws {
    let graph = try ungraphed()
    try FileManager.default.removeItem(
      atPath: URL(fileURLWithPath: graph).deletingPathExtension().path + ".cfg")
    let (said, _) = await followed(forAll(counter()), counted(graph))
    #expect(try #require(said.only).hasPrefix("proptastic: couldn't read spec Counter's graph"))
  }

  @Test func aStateOrAStepPastTLCsIntegersLeavesTheModel() throws {
    let following = try tracing(try ungraphed())
    try following.started(0)
    try following.stepped(1, [], drawn("increment"))
    try following.stepped(2, [], drawn("increment", [Int64(1) << 31]))
    try following.stepped(0, [], drawn("reset"))
    #expect(following.left == 2)
    try following.started(1 << 31)
    try following.stepped(0, [], drawn("reset"))
    try following.started(0)
    try following.stepped(1 << 31, [], drawn("increment"))
    #expect(following.left == 4)
    try following.started(0)
    try following.stepped(1, [], drawn("increment", [1.5]))
    #expect(following.steps.last(at: 2) == .seq([.text("Increment"), .other("1.5")]))
    #expect(following.runs == 4)
    #expect(following.steps.steps == 2)
    #expect(following.steps.distinct == 2)
    #expect(following.judgesLater)
    #expect(try following.failedLater() == false)
    try following.ended()
  }

  @Test func aNumberPastTLCsIntegersIsBeyondItWhereverItIs() {
    let past = TLA.number("2147483648")
    #expect(!SpecTraces<Int>.beyond(.number("2147483647")))
    #expect(!SpecTraces<Int>.beyond(.number("-2147483648")))
    #expect(SpecTraces<Int>.beyond(past))
    #expect(SpecTraces<Int>.beyond(.number("-2147483649")))
    #expect(SpecTraces<Int>.beyond(.seq([.text("a"), past])))
    #expect(SpecTraces<Int>.beyond(.seq([.number("1"), past])))
    #expect(SpecTraces<Int>.beyond(.map([.init("a", .number("1")), .init("b", past)])))
    #expect(SpecTraces<Int>.beyond(.set([past])))
    #expect(SpecTraces<Int>.beyond(.map([.init("a", past)])))
    #expect(SpecTraces<Int>.beyond(.map([.init("2147483648", .bool(true))])))
    #expect(!SpecTraces<Int>.beyond(.map([.init("2147483647", .bool(true))])))
    #expect(!SpecTraces<Int>.beyond(.map([.init("A", .other("null"))])))
  }

  @Test func eachStateAndLastIsKeptOnceByItsNumber() {
    let steps = TracedSteps()
    let zero = steps.state(["i": .number("0")])
    let one = steps.state(["i": .number("1")])
    #expect(steps.state(["i": .number("0")]) == zero)
    #expect(steps.state(at: one) == ["i": .number("1")])
    let increment = steps.last(.seq([.text("Increment")]))
    let reset = steps.last(.seq([.text("Reset")]))
    #expect(steps.last(.seq([.text("Increment")])) == increment)
    #expect(steps.last(at: reset) == .seq([.text("Reset")]))
    #expect(TracedSteps.action(of: .text("Reset")).isEmpty)
  }

  @Test func eachDistinctStepIsKeptOnceAndCountedEachTimeItsTaken() {
    let steps = TracedSteps()
    let (zero, one) = (steps.state(["i": .number("0")]), steps.state(["i": .number("1")]))
    let start = TracedSteps.Step.start(zero)
    let up = TracedSteps.Step(before: zero, last: steps.last(.seq([.text("Up")])), after: one)
    let still = TracedSteps.Step(before: one, last: steps.last(.seq([.text("Peek")])), after: one)
    let down = TracedSteps.Step(before: one, last: steps.last(.seq([.text("Down")])), after: zero)
    for step in [start, up, still, down, start, up, down] { steps.took(step) }
    #expect(steps.unjudged == [start, up, still, down])
    #expect(steps.steps == 5)
    #expect(steps.distinct == 3)
    #expect(steps.byAction == ["Up": 2, "Peek": 1, "Down": 2])
    #expect(!steps.anyNotAllowed)
    steps.judged([start: .taken, still: .unchanged])
    #expect(steps.unjudged == [up, down])
    #expect(steps.byAction == ["Up": 2, "Down": 2])
    steps.judged([up: .taken, down: .notAllowed])
    #expect(steps.verdict(down) == .notAllowed)
    #expect(steps.verdict(up) == .taken)
    #expect(steps.anyNotAllowed)
    #expect(steps.byAction == ["Up": 2])
  }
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

/// Spec `name`, whose module is `module`, as TLC judges it, with no graph.
private func tracedSpec(_ name: String, _ module: String, config: String) throws -> TracedSpec {
  let graph = URL(fileURLWithPath: try ungraphed(name, module, config: config))
  return try TracedSpec(
    SpecFiles(name: name, directory: graph.deletingLastPathComponent()), module: module)
}

/// Spec Switches as TLC judges it.
private func switches() throws -> TracedSpec {
  try tracedSpec(
    "Switches", switchesModule, config: "CONSTANT Names = {A, B}\nINIT Init\nNEXT Next\n")
}

/// Switches A and B, each on or off.
private func switched(_ first: Bool, _ second: Bool) -> TLAState {
  ["on": .map([.init("A", .bool(first)), .init("B", .bool(second))])]
}

/// A TLC that's never run: its jar is nowhere.
let neverRun = TLC(jar: URL(fileURLWithPath: "/nowhere.jar"), environment: [:])

/// The job that judges two steps of spec Switches': a run's start, and a flip of B.
private let switchesTraced = #"""
  ---- MODULE SwitchesTraced ----
  \* Written by proptastic: steps a property's runs took, each judged by spec Switches.
  EXTENDS SwitchesFollowed, TLC

  CONSTANTS A, B

  VARIABLE traced

  TracedStates == <<
    [on |-> (A :> FALSE @@ B :> FALSE)],
    [on |-> (A :> FALSE @@ B :> TRUE)]
  >>

  TracedLasts == <<<<"Flip", B>>>>

  TracedSteps == <<<<1, 0, 0>>, <<1, 1, 2>>>>

  TracedVerdict(step) ==
    LET after == TracedStates[step[3]]
        done == TracedLasts[step[2]]
    IN IF ENABLED (last' = done /\ on' = after.on /\ FollowedNext) THEN "taken"
       ELSE IF TracedStates[step[1]] = after /\ ~ENABLED (last' = done /\ FollowedNext)
            THEN "unchanged"
       ELSE "not"

  TracedJudged ==
    LET step == TracedSteps[traced]
        verdict == IF step[2] = 0 THEN IF FollowedInit THEN "taken" ELSE "not"
                   ELSE TracedVerdict(step)
    IN verdict = "taken" \/ PrintT(<<"proptastic", traced, verdict>>)

  TracedInit == /\ traced \in DOMAIN TracedSteps
                /\ last = <<"Init">>
                /\ on = TracedStates[TracedSteps[traced][1]].on

  TracedNext == UNCHANGED <<traced, last, on>> /\ TracedJudged

  ====

  """#

/// The job that says what spec Switches allows of a flip of B from all off, and the invariants of
/// all on.
private let switchesStep = #"""
  ---- MODULE SwitchesStep ----
  \* Written by proptastic: what spec Switches allows of a step it doesn't, and the invariants of the code's state.
  EXTENDS SwitchesFollowed, TLC

  CONSTANTS A, B

  VARIABLE traced

  TracedInit ==
    \/ /\ traced = "before" /\ last = <<"Init">>
       /\ on = (A :> FALSE @@ B :> FALSE)
    \/ /\ traced = "did" /\ last = <<"Flip", B>>
       /\ on = (A :> TRUE @@ B :> TRUE)

  TracedNext ==
    \/ /\ traced = "before" /\ traced' = "allowed" /\ last' = <<"Flip", B>> /\ FollowedNext
       /\ PrintT(<<"proptastic allowed", [on |-> on']>>)
    \/ /\ traced # "before" /\ UNCHANGED <<traced, last, on>>
  ====

  """#

/// What a TLC job is told of a spec's steps, and what it says.
@Suite struct TracedJobTests {
  @Test func theJobHoldsTheStepsAsDataAndJudgesEachByItsOneStepOut() throws {
    let spec = try switches()
    let steps = TracedSteps()
    let off = steps.state(switched(false, false))
    let flip = steps.last(.seq([.text("Flip"), .text("B")]))
    let flipped = TracedSteps.Step(
      before: off, last: flip, after: steps.state(switched(false, true)))
    let module = try TLCTraces(spec: spec).module("SwitchesTraced", steps, [.start(off), flipped])
    #expect(module == switchesTraced)
  }

  @Test func eachStepIsTheSpecsUnlessTLCSaysOtherwise() {
    let one = TracedSteps.Step.start(1)
    let two = TracedSteps.Step(before: 1, last: 1, after: 2)
    let three = TracedSteps.Step(before: 2, last: 1, after: 2)
    let printed = """
      <<"proptastic", 2, "not">>
      <<"proptastic", 3, "unchanged">>
      <<"proptastic", 4, "not">>
      <<"proptastic", 0, "not">>
      Model checking completed. No error has been found.
      """
    #expect(
      TLCTraces.verdicts(printed, [one, two, three])
        == [one: .taken, two: .notAllowed, three: .unchanged])
  }

  @Test func aStepTLAPlusHasNoValueOfCantBeJudged() throws {
    let spec = try switches()
    let steps = TracedSteps()
    let off = steps.state(switched(false, false))
    let flip = steps.last(.seq([.text("Flip"), .other("1.5")]))
    let step = TracedSteps.Step(before: off, last: flip, after: off)
    #expect(
      throws: ModelFailure(
        description: "proptastic: TLC couldn't judge spec Switches's steps: TLA+ has no value 1.5")
    ) { try TLCTraces(spec: spec).judged(by: neverRun, steps, [step]) }
    let none = TracedSteps()
    let odd = none.state(["on": .other("null")])
    #expect(throws: NotTLA.self) { try TLCTraces(spec: spec).module("M", none, [.start(odd)]) }
  }

  @Test func theFailedStepsModuleStartsBeforeItAndAtTheCodesState() throws {
    let spec = try switches()
    let invariants = Invariants(spec.config, tlc: nil, mutant: false)
    let step = TracedStep(spec: spec, invariants: invariants, tlc: neverRun)
    let module = try step.module(
      "SwitchesStep", switched(false, false), .seq([.text("Flip"), .text("B")]),
      switched(true, true))
    #expect(module == switchesStep)
    let odd: TLAState = ["on": .other("null")]
    let flip = TLA.seq([.text("Flip"), .text("B")])
    #expect(throws: NotTLA.self) { try step.module("M", odd, flip, switched(true, true)) }
    #expect(throws: NotTLA.self) { try step.module("M", switched(true, true), flip, odd) }
  }

  @Test func theFailedStepsModulePrintsTheInvariantsButInAMutantsRun() throws {
    let spec = try tracedSpec(
      "Counter", counterModule, config: "CONSTANT Max = 3\nINIT Init\nNEXT Next\nINVARIANT Small\n")
    let before: TLAState = ["i": .number("0")]
    let increment = TLA.seq([.text("Increment")])
    for mutant in [false, true] {
      let invariants = Invariants(spec.config, tlc: nil, mutant: mutant)
      let module = try TracedStep(spec: spec, invariants: invariants, tlc: neverRun)
        .module("CounterStep", before, increment, before)
      #expect(
        module.contains(
          "     /\\ i = 0\n     /\\ PrintT(<<\"Small\", Small>>)\n\nTracedNext ==\n") == !mutant)
      #expect(!module.contains("CONSTANTS"))
    }
  }

  @Test func aStepTLAPlusHasNoValueOfSaysWhyTLCSaidNothing() throws {
    let spec = try switches()
    let invariants = Invariants(spec.config, tlc: nil, mutant: false)
    let step = TracedStep(spec: spec, invariants: invariants, tlc: neverRun)
    let odd = TLA.seq([.text("Flip"), .other("1.5")])
    #expect(
      step.of(switched(false, false), odd, switched(true, false))
        == TracedStep.Said(allowed: nil, invariants: ["  TLC said TLA+ has no value 1.5"]))
    #expect(
      step.detail(switched(false, false), odd, switched(true, false))
        == "\n  did     on = {A=true, B=false}\n  TLC said TLA+ has no value 1.5")
  }

  @Test func theStatesTLCSaysTheSpecAllowsAreEachReadOnce() {
    let printed = """
      <<"proptastic allowed", [i |-> 1]>>
      <<"proptastic allowed", [i |-> 1]>>
      <<"proptastic allowed", 3>>
      <<"proptastic allowed", [i |-> 2]>>
      """
    #expect(TracedStep.allowed(printed) == [["i": .number("1")], ["i": .number("2")]])
  }

  @Test func aSpecThatKeepsItsOwnHistoryNeedsItsConfigsInitAndNext() throws {
    let own = "---- MODULE Own ----\nVARIABLES last, i\nInit == i = 0\nNext == i' = i\n====\n"
    let config = "NEXT Next\n"
    let graph = URL(fileURLWithPath: try ungraphed("Own", own, config: config))
    #expect(
      throws: ModelFailure(
        description: "proptastic: \(graph.deletingPathExtension().path).tla can't be followed: "
          + "the config names no INIT")
    ) {
      try TracedSpec(
        SpecFiles(name: "Own", directory: graph.deletingLastPathComponent()), module: own)
    }
    #expect(throws: ModelFailure.self) { try tracedSpec("Own", own, config: "INIT Init\n") }
    let kept = try tracedSpec("Own", own, config: "INIT Init\n" + config)
    #expect(throws: ModelFailure.self) {
      try tracedSpec(
        "Own", own.replacing("VARIABLES last, i", with: "VARIABLE i"),
        config: "SPECIFICATION Spec\n")
    }
    #expect(kept.variables == ["i"])
    #expect(kept.initial == "Init")
    #expect(kept.next == "Next")
    #expect(kept.followed.actions.isEmpty)
  }
}
