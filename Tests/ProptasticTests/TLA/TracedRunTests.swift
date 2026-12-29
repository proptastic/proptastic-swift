import Foundation
import Testing

@testable import Proptastic

/// A step a run took, as `said` shows it.
private func taken(_ name: String, _ arguments: [Any]) -> TakenStep {
  TakenStep(writing: { said(name, arguments) }, kept: [])
}

/// Spec Pair: two counts, `i` raised by one, `j` kept.
private let pairModule = #"""
  ---- MODULE Pair ----
  EXTENDS Naturals
  VARIABLES i, j
  Init == i = 0 /\ j = 0
  Up == i' = i + 1 /\ j' = j
  Next == Up
  ====
  """#

/// Spec Pair's runs being followed by TLC traces, the state its variables as they are, within the
/// model while `i` is under 100.
private func pair() throws -> SpecTraces<[String: Int]> {
  let graph = try ungraphed("Pair", pairModule, config: "INIT Init\nNEXT Next\n")
  let followed = spec(
    "Pair", graph: graph, variables: { (state: [String: Int]) in state },
    within: { state in (state["i"] ?? 0) < 100 })
  let route = try followed.route(
    in: URL(fileURLWithPath: "/"), settings: Settings(), environment: [:], unreachable: [])
  return try #require(route as? SpecTraces<[String: Int]>)
}

/// Spec Pair's step `up`, drawn, taking nothing.
private func up() -> DrawnStep<[String: Int]> {
  DrawnStep(kind: 0, said: said("up", []), taking: .returns { _ in }, name: "up", arguments: [])
}

/// The counts `i` and `j`.
private func counts(_ first: Int, _ second: Int) -> [String: Int] {
  ["i": first, "j": second]
}

/// Steps of a spec with no graph, followed one at a time as a run takes them.
@Suite struct TracedRunTests {
  @Test func aRunLeavesTheModelWhenAnyValueIsPastTLCsIntegersOrTheConstants() throws {
    let following = try pair()
    try following.started(counts(0, 0))
    #expect(following.steps.unjudged == [.start(1)])
    try following.stepped(counts(1, 1 << 31), [], up())
    #expect(following.left == 1)
    try following.started(counts(0, 1 << 31))
    try following.stepped(counts(1, 0), [], up())
    #expect(following.left == 2)
    try following.started(counts(0, 0))
    try following.stepped(counts(200, 0), [], up())
    #expect(following.left == 3)
    #expect(following.steps.unjudged == [.start(1)])
    #expect(following.said.map(\.0) == ["model", "outcomes"])
  }

  @Test func everyStepMustGiveEverySpecVariableAndOnlyThose() throws {
    let following = try pair()
    try following.started(counts(0, 0))
    try following.stepped(counts(1, 0), [], up())
    let missing = #expect(throws: Left.self) { try following.stepped(["i": 2], [], up()) }
    #expect(missing?.message.hasSuffix(", and the state doesn't give its variable j") == true)
    var extra = counts(2, 0)
    for key in ["z", "y", "x", "w", "v", "b", "a", "c"] { extra[key] = 0 }
    let more = #expect(throws: Left.self) { try following.stepped(extra, [], up()) }
    #expect(more?.message.hasSuffix(", and a isn't one of its variables") == true)
  }

  @Test func judgingAStartOrAStepTLCDidntAllowFailsThere() throws {
    let following = try pair()
    let (zero, one) = (
      following.steps.state(["i": .number("0"), "j": .number("0")]),
      following.steps.state(["i": .number("1"), "j": .number("0")])
    )
    let raised = following.steps.last(.seq([.text("Up")]))
    following.steps.judged([
      .start(zero): .taken, .start(one): .notAllowed,
      TracedSteps.Step(before: zero, last: raised, after: one): .notAllowed,
    ])
    following.judging = neverRun
    try following.started(counts(0, 0))
    let start = #expect(throws: Left.self) { try following.started(counts(1, 0)) }
    #expect(
      start?.message == "the state steps start from, {i=1, j=0}, isn't one of spec Pair's initial "
        + "states")
    #expect(start?.through?.taken.isEmpty == true)
    try following.started(counts(0, 0))
    let step = #expect(throws: Left.self) {
      try following.stepped(counts(1, 0), [taken("up", [])], up())
    }
    #expect(
      step?.message.hasSuffix("\nstep 1 is not one spec Pair allows: up()") == true)
    #expect(step?.through?.taken.count == 1)
    try following.ended()
  }
}
