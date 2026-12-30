import Testing

@testable import Proptastic

/// A purse that spends up to `over` cents more than it holds, drawn from what it holds.
func spendingUpTo(over: Int64) -> Steps<Purse> {
  steps { Purse() }
    .step("pay", cents()) { purse, cents in purse.cents += cents }
    .step(
      "spend",
      fromState { (purse: Purse) in integers(Int64.self).atLeast(1).atMost(purse.cents + over) }
    ) { purse, cents in purse.cents -= cents }
    .when { purse in purse.cents + over > 0 }
    .invariant("never in debt") { purse in purse.cents >= 0 }
}

@Suite struct FromStateTests {
  @Test func aStepDrawsFromTheDomainTheStateGivesOnceItsPreconditionHolds() async throws {
    #expect(await failures(forAll(spendingUpTo(over: 0)).tries(30)).isEmpty)
    #expect(
      try await failure(forAll(spendingUpTo(over: 1))) == """
        invariant "never in debt" broke after step 1: spend(1)

        aStepDrawsFromTheDomainTheStateGivesOnceItsPreconditionHolds() failed after 2 tries \
        (seed 0x5eed)
          shrunk steps: 1. spend(1)
                pin it: .example(step("spend", 1 as Int64))  // typed pins come from @StepBuilder
        """)
  }

  @Test func aPinGivesTheValueTakenAsWritten() async throws {
    let pinned = forAll(spendingUpTo(over: 0)).tries(0)
      .example(step("pay", 5 as Int64), step("spend", 7 as Int64))
    #expect(
      try await failure(pinned).hasPrefix(
        "invariant \"never in debt\" broke after step 2: spend(7)\n"))
  }

  @Test func aStepSkippedAsItGoesDrawsNoArgumentsAndTheRunGoesOn() async throws {
    let script = Script<Purse>(lent: .replay(try Choices(parsing: "1/1 1/1 1/1 0/1 0/0 0/1")))
    try spendingUpTo(over: 0).play(script)
    #expect(script.played == 2)
    #expect(
      await failures(forAll(spendingUpTo(over: 0)).example(step("spend", 1))) == [
        """
        proptastic: step "spend" takes (Int64), and the example gives (Int): write each \
        argument as its type, such as 1 as Int64
        """
      ])
  }

  @Test func aRunThatFailsAsItGoesDrawsNothingPastTheStepThatFailed() throws {
    let source = Source.replay(try Choices(parsing: "1/1 1/1 0/0"))
    #expect(throws: Proptastic.Traced.self) { try spendingUpTo(over: 1).play(Script(lent: source)) }
    #expect("\(source.choices)" == "1/1 1/1 0/0")
  }

  @Test func onlyStepsThatDrawFromWhatTheRunHasDoneDrawAsItGoes() {
    #expect(!purse().asItGoes)
    #expect(spendingUpTo(over: 0).asItGoes)
    #expect(steps { Bank() }.step("deposit", accounts, cents()) { _, _, _ in }.asItGoes)
  }

  @Test func aDomainWithNoValuesFailsTheStepThatDrewIt() async throws {
    let held = fromState { (purse: Purse) in integers(Int64.self).atLeast(1).atMost(purse.cents) }
    let empty = steps { Purse() }.step("spend", held) { purse, cents in purse.cents -= cents }
    let said = try await failure(forAll(empty))
    #expect(said.hasPrefix("proptastic: "))
    #expect(said.contains("\nstep 1 failed: spend(…)\n"))
    #expect(
      said.hasSuffix(
        "pin it: .seed(0x5eed)  // no source form for this input\n"
          + "        replay: PROPTASTIC_REPLAY=pt1_c42e8e54_1_0"))
  }

  @Test func theClosureTakesTheStepsOwnState() async {
    let other = steps { Purse() }.step("spend", fromState { (count: Int) in 0...count }) { _, _ in }
    #expect(
      await failures(forAll(other)) == [
        "proptastic: fromState takes the steps' state, Purse, and this one takes Int"
      ])
  }
}
