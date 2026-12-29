import Foundation
import Testing

@testable import Proptastic

/// A step a run took, as `said` shows it.
private func taken(_ name: String, _ arguments: [Any]) -> TakenStep {
  TakenStep(writing: { said(name, arguments) }, kept: [])
}

/// The package's root, where the fixtures are.
private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// The step `name` drawn with `arguments`, taking nothing.
private func drawn(_ name: String, _ arguments: [Any] = []) -> DrawnStep<[String: Int]> {
  DrawnStep(
    kind: 0, said: said(name, arguments), taking: .returns { _ in }, name: name,
    arguments: arguments)
}

/// Spec `name`'s runs being followed, its graph in the fixtures, the state its variables as they
/// are, within the model while `within` says.
private func following(
  _ name: String, settings: Settings = Settings(),
  within: @escaping ([String: Int]) -> Bool = { _ in true }
) throws -> SpecFollowing<[String: Int]> {
  let followed = spec(
    name, graph: "Fixtures/models/tla/\(name).dot", variables: { (state: [String: Int]) in state },
    within: within)
  return try followed.following(in: root, settings: settings, environment: [:], unreachable: [])
}

/// A state whose variables can't be written once its count is 1 or more.
private struct Odd: Encodable {
  let count: Int

  func encode(to encoder: any Encoder) throws {
    if count >= 1 {
      var items = encoder.unkeyedContainer()
      try items.encode(count)
    } else {
      var members = encoder.container(keyedBy: Key.self)
      try members.encode(count, forKey: .i)
    }
  }

  private enum Key: CodingKey { case i }
}

@Suite struct SpecFollowingTests {
  @Test func explainedAClaimSaysItsLongForm() throws {
    let counter = try following("Counter") { _ in true }
    let explained = counter.claim(random: 5, pointed: Pointed(), explain: true)
    #expect(explained.contains("\n    the runs: 5, drawn at random, each a whole sequence of"))
    #expect(!counter.claim(random: 5, pointed: Pointed(), explain: false).contains("the runs:"))
  }

  @Test func aRunThatFollowsASpecTakesOneWay() throws {
    var run = try seeded(Reporting { _ in }, [:])
    #expect(run.mayWalk)
    run.following = try following("Counter")
    #expect(!run.mayWalk)
  }

  @Test func eachStepTakenCountsItsActionAndTheEdgeItTook() throws {
    let counter = try following("Counter") { state in (state["i"] ?? 0) <= 2 }
    try counter.started(["i": 0])
    try counter.stepped(["i": 1], [], drawn("increment"))
    try counter.stepped(["i": 2], [], drawn("increment"))
    try counter.stepped(["i": 0], [], drawn("reset"))
    try counter.stepped(["i": 1], [], drawn("increment"))
    #expect(counter.taken == ["Increment": 3, "Reset": 1])
    #expect(counter.reached.count == 4)
    #expect(counter.changed == 4)
    try counter.stepped(["i": 3], [], drawn("increment"))
    try counter.stepped(["i": 0], [], drawn("reset"))
    #expect(counter.left == 2)
    #expect(counter.changed == 4)
    #expect(counter.runs == 1)
    let claim = counter.claim(random: 0, pointed: Pointed(), explain: false)
    #expect(claim.contains(" 4 of 19 edges reached) "))
    #expect(counter.floor(seed: Seed(0x5eed), rerun: "swift test") == nil)
    let never = try following("Counter")
    #expect(
      never.floor(seed: Seed(0x5eed), rerun: "swift test")?.message.hasSuffix(
        "(seed 0x5eed), so following it said nothing of that step: widen the steps, or say why it "
          + "can't with .unreachable(\"Increment\", \"…\")\n  rerun: swift test") ?? false)
    try never.started(["i": 0])
    #expect(throws: Left.self) { try never.stepped(["i": 5], [], drawn("increment")) }
  }

  @Test func whatWasAllowedIsTheSpecsStepForThoseArguments() throws {
    let reserve = try following("Reserve")
    try reserve.started(["position": 80, "reserved": 0])
    #expect(throws: Left.self) {
      try reserve.stepped(
        ["position": 80, "reserved": 30], [taken("reserve", ["A"])], drawn("reserve", ["A"]))
    }
    do {
      try reserve.stepped(
        ["position": 80, "reserved": 30], [taken("reserve", ["A"])], drawn("reserve", ["A"]))
    } catch {
      #expect(
        error.message.hasSuffix(
          "step 1 is not one spec Reserve allows: reserve(\"A\")\n  allowed position = 80, reserved "
            + "= 15\n  did     position = 80, reserved = 30\n  differs reserved 15 → 30"))
      #expect(error.key == "spec Reserve")
      #expect(
        error.more.said()
          == "\n  invariants Within, Accounted not checked: the steps don't name status, which TLC "
          + "needs")
    }
  }

  @Test func theTLCTheSettingsNameIsFromThePackagesRoot() throws {
    let given = try Settings(environment: ["PROPTASTIC_TLC": "tlc.jar"])
    let reserve = try following("Reserve", settings: given)
    #expect(reserve.invariants.tlc?.jar.path == root.appendingPathComponent("tlc.jar").path)
    #expect(try following("Reserve").invariants.tlc == nil)
  }

  @Test func aMutantsRunChecksNoInvariant() throws {
    let mutant = try Settings(environment: ["PROPTASTIC_MUTANT": "m1"])
    let reserve = try following("Reserve", settings: mutant)
    try reserve.started(["position": 80, "reserved": 0])
    do {
      try reserve.stepped(["position": 80, "reserved": 30], [], drawn("reserve", ["A"]))
      Issue.record("the step was followed")
    } catch {
      #expect(error.more.said().isEmpty)
    }
  }

  @Test func theNearestStateTheSpecAllowedIsTheOneWithFewestDifferences() {
    let did: TLAState = ["a": .number("1"), "b": .number("1")]
    let detail = TLA.detail(
      allowed: [
        ["a": .number("2"), "b": .number("2")], did, ["a": .number("3"), "b": .number("1")],
        ["a": .number("1"), "b": .number("4")],
      ], before: [], did: did)
    #expect(detail.hasSuffix("\n  differs a 3 → 1"))
    #expect(
      TLA.detail(allowed: [], before: [], did: did)
        == "  allowed nothing: the spec has no such step here\n  did     a = 1, b = 1")
  }

  @Test func variablesThatCantBeWrittenPartWayEndTheRun() throws {
    let followed = spec(
      "Counter", graph: "Fixtures/models/tla/Counter.dot",
      variables: { (count: Int) in Odd(count: count) }, within: { _ in true })
    let counter = try followed.following(
      in: root, settings: Settings(), environment: [:], unreachable: [])
    try counter.started(0)
    #expect(throws: Left.self) {
      try counter.stepped(
        1, [],
        DrawnStep(
          kind: 0, said: said("increment", []), taking: .returns { _ in }, name: "increment"))
    }
  }

  @Test func aStepWithNoNameOrArgumentsIsNoAction() {
    let step = SpecStep(DrawnStep<Int>(kind: 0, said: said("", []), taking: .returns { _ in }))
    #expect(step.action.isEmpty)
    #expect(step.plain == [])
  }

  @Test func onlyOverHalfTheStepsLeavingIsWarnedOf() {
    #expect(SpecFollowing<Int>.warned(50).isEmpty)
    #expect(SpecFollowing<Int>.warned(51).hasPrefix("\n! most steps left the model"))
  }

  @Test func whatAFailureSaysLaterIsSaidOnceShown() {
    let later = Later { "\n  keeps   invariant Within" }
    #expect(later == later)
    #expect(later != Later { "" })
    let trace = Trace(taken: [], state: nil, ending: .spec(key: "spec S", more: later))
    #expect(trace.later == "\n  keeps   invariant Within")
    #expect(trace.key == "spec S")
    #expect(trace.line == nil)
    #expect(Trace(taken: [], state: nil, ending: .failed).later.isEmpty)
  }
}
