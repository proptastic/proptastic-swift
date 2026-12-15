import Foundation
import Testing

@testable import Proptastic

/// Spec Counter's graph, from the package's root.
private let counterGraph = "Fixtures/models/tla/Counter.dot"

/// A counter that increments by `by` and resets, as spec Counter's steps do when `by` is 1.
private func counter(by: Int = 1, start: Int = 0) -> Steps<Int> {
  steps { start }
    .step("increment") { count in count += by }
    .step("reset") { count in count = 0 }
}

/// Spec Counter, the state its count `i`, within the model up to `most`.
private func counted(within most: Int = 8, graph: String = counterGraph) -> Spec<Int> {
  spec(
    "Counter", graph: graph, variables: { count in ["i": count] },
    within: { count in count <= most })
}

/// What following `spec` with `stateful`, seeded 0x5eed, reported, and what its pass told, its
/// files kept by `origin`, if any.
private func followed(
  _ stateful: StatefulProperty<Int>, _ spec: Spec<Int> = counted(), launch: Launch = [:],
  keeping origin: Origin? = nil
) async -> (said: [String], told: [String]) {
  let told = Seen()
  let said = await reported { reporting in
    var telling = reporting
    telling.tell = { line in told.add(line) }
    await stateful.seed(0x5eed).follows(
      spec, reporting: telling, keeping: origin, launch: launch)
  }
  return (said, told.all)
}

@Suite struct SpecTests {
  @Test func aPassSaysWhatItFollowedHowOftenEachActionCameUpAndHowSure() async throws {
    let (said, told) = await followed(forAll(counter()).tries(20))
    #expect(said.isEmpty)
    let lines = try #require(told.only).split(separator: "\n")
    #expect(
      lines[0].hasPrefix(
        "followed spec Counter sha256:989bea44 on 20 runs (TLC: 10 states, "))
    #expect(lines[0].contains(" of 19 edges reached) · actions Increment "))
    #expect(lines[0].contains(" · Reset "))
    #expect(lines[0].hasSuffix(" · left the model 0%"))
    #expect(
      lines[1]
        == "  how sure: 0 of 20 runs failed, so under 14% of runs drawn this way fail it (95% "
        + "confidence)")
  }

  @Test func aPasssEventSaysHowSureItIsOfItsRunsAsItsLineDoes() async throws {
    let package = try Package()
    let (said, told) = await followed(forAll(counter()).tries(30), keeping: package.origin)
    #expect(said.isEmpty)
    let sure = try #require(try SaidSure(try package.event()))
    #expect(sure == .of(30, "runs"))
    #expect(try #require(told.only).split(separator: "\n")[1] == sure.line)
  }

  @Test func aStepTheSpecDoesntTakeFailsShrunkSayingWhatDiffers() async throws {
    let (said, told) = await followed(forAll(counter(by: 2)))
    #expect(told.isEmpty)
    let failure = try #require(said.only)
    #expect(
      failure.hasPrefix(
        """
        does not follow spec Counter sha256:989bea44 (TLA+)
        step 1 is not one spec Counter allows: increment()
          allowed i = 1
          did     i = 2
          differs i 1 → 2

        """))
    #expect(failure.contains("  shrunk steps: 1. increment()    ← 2\n"))
  }

  @Test func aStepThatChangesNothingFailsWhereTheSpecHasSuchAStep() async throws {
    let (said, _) = await followed(forAll(counter(by: 0)))
    #expect(
      try #require(said.only).hasPrefix(
        """
        does not follow spec Counter sha256:989bea44 (TLA+)
        step 1 is not one spec Counter allows: increment()
          allowed i = 1
          did     i = 0
          differs i 1 → 0

        """))
  }

  @Test func aStepTheSpecHasNoneOfPassesWhenItChangesNothingAndFailsWhenItDoes() async throws {
    let peeking = counter().step("peek") { _ in }
    let (passed, _) = await followed(forAll(peeking).tries(20))
    #expect(passed.isEmpty)
    let below = counter().step("decrement") { count in count -= 1 }
    let (said, _) = await followed(forAll(below))
    let failure = try #require(said.only)
    #expect(failure.contains("step 1 is not one spec Counter allows: decrement()\n"))
    #expect(
      failure.contains(
        """
          allowed nothing: the spec has no such step here
          did     i = -1
          changed i 0 → -1

        """))
  }

  @Test func aRunMustStartFromAnInitialState() async throws {
    let (said, _) = await followed(forAll(counter(start: 3)))
    #expect(
      try #require(said.only).hasPrefix(
        "the state steps start from, {i=3}, isn't one of spec Counter's initial states\n"))
  }

  @Test func aStateOutsideTheModelIsCountedAndTheRestOfItsRunNotChecked() async throws {
    let (said, told) = await followed(
      forAll(counter()).tries(20).unreachable("Increment", "past the model"), counted(within: 0))
    #expect(said.isEmpty)
    let claim = try #require(told.only)
    #expect(claim.contains(" · left the model "))
    #expect(
      claim.hasSuffix(
        "\n! most steps left the model: widen the constants TLC checked, or draw steps within them"
      ))
    let outside = forAll(counter(start: 9)).tries(5).unreachable("Increment", "out")
      .unreachable("Reset", "out")
    let (none, all) = await followed(outside, counted())
    #expect(none.isEmpty)
    #expect(try #require(all.only).contains(" · left the model 100%\n"))
  }

  @Test func anActionThatNeverCameUpFailsAPassSayingHowToSeeItAgain() async throws {
    let increments = steps { 0 }.step("increment") { count in count += 1 }
    let (said, told) = await followed(forAll(increments).tries(5))
    #expect(told.isEmpty)
    #expect(
      try #require(said.only)
        == "spec Counter's action Reset never came up in 5 runs (seed 0x5eed), so following it "
        + "said nothing of that step: widen the steps, or say why it can't with "
        + ".unreachable(\"Reset\", \"…\")")
  }

  @Test func anUnreachableActionIsSaidWhyAndFailsWhenItComesUp() async throws {
    let increments = steps { 0 }.step("increment") { count in count += 1 }
    let (said, told) = await followed(
      forAll(increments).tries(5).unreachable("Reset", "nothing resets"))
    #expect(said.isEmpty)
    #expect(try #require(told.only).contains(" · Reset unreachable (nothing resets) · "))
    let (failed, _) = await followed(
      forAll(counter()).tries(20).unreachable("Reset", "nothing resets"))
    let failure = try #require(failed.only)
    #expect(failure.hasPrefix("spec Counter's action Reset came up "))
    #expect(failure.hasSuffix(" (seed 0x5eed), but .unreachable said: nothing resets"))
  }

  @Test func aSpecThatCantBeFollowedIsRefused() async throws {
    let (unknown, _) = await followed(forAll(counter()).unreachable("Expire", "no clock"))
    #expect(unknown == ["proptastic: spec Counter has no action Expire: it has Increment, Reset"])
    let (missing, _) = await followed(forAll(counter()), counted(graph: "nowhere/Counter.dot"))
    #expect(try #require(missing.only).hasPrefix("proptastic: couldn't read spec Counter's graph "))
    #expect(
      try #require(missing.only).hasSuffix("/Counter.dot: run TLC with -dump dot,actionlabels"))
    let (unread, _) = await followed(forAll(counter()), launch: ["PROPTASTIC_TRIES": "ten"])
    #expect(try #require(unread.only).hasPrefix("proptastic: PROPTASTIC_TRIES is ten,"))
    let (refused, _) = await followed(forAll(steps { 0 }))
    #expect(refused == ["proptastic: steps(…) needs at least one .step(…) to take"])
  }

  @Test func theSpecIsWhereTheSettingsSayModelsAre() async throws {
    let named = spec(
      "Counter", variables: { (count: Int) in ["i": count] }, within: { _ in true })
    let launch: Launch = ["PROPTASTIC_MODELS": "Fixtures/models"]
    let (said, told) = await followed(forAll(counter()).tries(20), named, launch: launch)
    #expect(said.isEmpty)
    #expect(told.count == 1)
    let (missing, _) = await followed(forAll(counter()), named)
    #expect(try #require(missing.only).contains("models/tla/Counter.dot: run TLC"))
  }

  @Test func variablesThatArentAStructOrAMapFailTheRun() async throws {
    let listed = spec(
      "Counter", graph: counterGraph, variables: { (count: Int) in [count] }, within: { _ in true })
    let (said, _) = await followed(forAll(counter()), listed)
    #expect(
      try #require(said.only).hasPrefix(
        "proptastic: spec(…)'s variables are a struct or a map of each variable's value, and "
          + "they gave [0]\n"))
  }

  @Test func aPassSaysThePublicWayToo() async {
    let outside = "/proptastic-tests/outside-any-package/Tests.swift"
    await forAll(counter(), filePath: outside).seed(0x5eed).tries(20).follows(counted())
    await withKnownIssue {
      await forAll(counter(by: 2), filePath: outside).seed(0x5eed).follows(counted())
    }
  }

  @Test func aPasssEventNamesTheSpecAndEachActionsSteps() async throws {
    let package = try Package()
    let issues = await reported { reporting in
      let resets = steps { 0 }.step("reset") { count in count = 0 }
      await forAll(resets).seed(0x5eed).tries(20).unreachable("Increment", "never").follows(
        counted(), reporting: Reporting(say: reporting.say, tell: { _ in }),
        keeping: package.origin)
    }
    #expect(issues.isEmpty)
    let event = try package.event()
    #expect(event["reason"] as? String == "property-passed")
    let model = try #require(event["model"] as? [String: Any])
    #expect(model["kind"] as? String == "TLA+")
    #expect(model["version"] as? String == "sha256:989bea44")
    let outcomes = try #require(event["outcomes"] as? [[String: Any]])
    #expect(outcomes.map { $0["name"] as? String } == ["Increment", "Reset"])
    #expect(outcomes[0]["count"] as? Int == 0)
    #expect(try #require(outcomes[1]["count"] as? Int) > 0)
    #expect(outcomes[0]["unreachable"] as? String == "never")
    #expect(outcomes[1]["unreachable"] == nil)
    #expect(outcomes.allSatisfy { outcome in outcome["about"] is NSNull })
  }
}
