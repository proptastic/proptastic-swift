import Testing

@testable import Proptastic

/// The steps of a purse as `@StepBuilder` would write them, by hand, as this target has no macros:
/// `pay` and `spend` typed, each pinned as `PurseStep`'s function.
struct PurseSteps: BuiltSteps {
  let steps: Steps<Purse>

  /// Paying in, `PurseStep.pay(_:)`.
  func pay(_ cents: some IntoDomain<Int64>) -> Self {
    Self(
      steps: steps.built("pay", pinnedAs: "PurseStep.pay(_:)", cents) { purse, cents in
        purse.cents += cents
      })
  }

  /// Spending, `PurseStep.spend(cents:)`.
  func spend(cents: some IntoDomain<Int64>) -> Self {
    Self(
      steps: steps.built("spend", pinnedAs: "PurseStep.spend(cents:)", cents) { purse, cents in
        purse.cents -= cents
      })
  }
}

/// A purse whose steps are typed, and never in debt.
func typedPurse() -> PurseSteps {
  let start = PurseSteps(steps: steps { Purse() })
  return PurseSteps(
    steps: start.pay(cents()).spend(cents: cents()).steps
      .invariant("never in debt") { purse in purse.cents >= 0 })
}

/// A hand-written step of each arity, named for how many arguments it takes.
let arities = ["none", "one", "two", "three", "four", "five", "six"]

/// What a step of each arity over `Int64`s takes, as a pin that gives others is told.
let takenByArity = (0...6).map { count in
  "(" + Array(repeating: "Int64", count: count).joined(separator: ", ") + ")"
}

@Suite struct BuiltTests {
  @Test func aTypedStepPinsAsItsFunctionWithNoNote() async throws {
    let report = try await failure(forAll(typedPurse()))
    #expect(
      report == """
        invariant "never in debt" broke after step 1: spend(1)

        aTypedStepPinsAsItsFunctionWithNoNote() failed after 1 try (seed 0x5eed)
          shrunk steps: 1. spend(1)
                pin it: .example(PurseStep.spend(cents: 1 as Int64))
        """)
  }

  @Test func aStepByItsNameAmongTypedOnesNotesWhereTypedPinsComeFrom() throws {
    let typed = StepName("spend", pinnedAs: "PurseStep.spend(cents:)").said([1 as Int64])
    let byName = StepName("clear").said([])
    #expect(typed.shown.flat == "spend(1)")
    #expect(!typed.byName && byName.byName)
    let alone = Trace(taken: [typed], state: nil, ending: .failed)
    #expect(alone.note.isEmpty)
    let mixed = Trace(taken: [typed, byName], state: nil, ending: .failed)
    #expect(mixed.note == typedPins)
    let source = try #require(mixed.source)
    #expect(source.flat == ".example(PurseStep.spend(cents: 1 as Int64), step(\"clear\"))")
  }

  @Test func aTypedPinReplaysAsThePinByItsName() async throws {
    let pinned = forAll(typedPurse()).tries(0).example(step("pay", 2 as Int64))
      .example(step("pay", 1 as Int64), step("spend", 3 as Int64))
    #expect(
      try await failure(pinned) == """
        invariant "never in debt" broke after step 2: spend(3)

        aTypedPinReplaysAsThePinByItsName() failed on example 2 of 2
          steps:
            1. pay(1)
            2. spend(3)
        """)
  }

  @Test func aPinFunctionIsReadFromItsCompoundName() {
    #expect(PinFunction("BankingStep.reset()").labels.isEmpty)
    #expect(PinFunction("BankingStep.reset()").function == "BankingStep.reset")
    #expect(PinFunction("BankingStep.move(_:to:)").labels == [nil, "to"])
    #expect(PinFunction("reset") == PinFunction("reset()"))
    let labeled = PinFunction("BankingStep.move(_:to:)").labeled([.text("1"), .text("2")])
    #expect(labeled == [.text("1"), .field(prefix: "to: ", value: .text("2"))])
  }

  @Test func aTypedPinTakesAHandleByItsStepBuildersReference() throws {
    #expect(PinFunction("BankingStep.reset()").owner == "BankingStep")
    #expect(PinFunction("reset()").owner.isEmpty)
    let name = StepName("move", pinnedAs: "BankingStep.move(_:to:)")
    let said = name.said([handle("account", 2), 5 as Int64])
    #expect(said.shown.flat == "move(account2, 5)")
    let source = try #require(said.source)
    #expect(source.flat == "BankingStep.move(BankingStep.account(2), to: 5 as Int64)")
    #expect(
      StepName("move").said([handle("account", 2)]).source?.flat
        == "step(\"move\", handle(\"account\", 2))")
  }

  @Test func handWrittenStepsOfEveryArityGoBetweenTypedOnes() {
    let one = 1...1 as ClosedRange<Int64>
    let built = PurseSteps(steps: steps { Purse() }).pay(cents())
      .step("none") { purse in purse.cents = 0 }
      .step("one", one) { purse, first in purse.cents += first }
      .step("two", one, one) { purse, first, _ in purse.cents += first }
      .step("three", one, one, one) { purse, first, _, _ in purse.cents += first }
      .step("four", one, one, one, one) { purse, first, _, _, _ in purse.cents += first }
      .step("five", one, one, one, one, one) { purse, first, _, _, _, _ in purse.cents += first }
      .step("six", one, one, one, one, one, one) { purse, first, _, _, _, _, _ in
        purse.cents += first
      }
      .spend(cents: cents())
    let kinds = built.steps.kinds
    #expect(kinds.map(\.name) == ["pay"] + arities + ["spend"])
    #expect(kinds.allSatisfy { kind in !kind.awaits })
    #expect(kinds.map(\.takes) == ["(Int64)"] + takenByArity + ["(Int64)"])
  }

  @Test func handWrittenStepsThatAwaitOfEveryArityGoBetweenTypedOnes() {
    let one = 1...1 as ClosedRange<Int64>
    let built = PurseSteps(steps: steps { Purse() }).pay(cents())
      .step("none") { _ in await Task.yield() }
      .step("one", one) { _, _ in await Task.yield() }
      .step("two", one, one) { _, _, _ in await Task.yield() }
      .step("three", one, one, one) { _, _, _, _ in await Task.yield() }
      .step("four", one, one, one, one) { _, _, _, _, _ in await Task.yield() }
      .step("five", one, one, one, one, one) { _, _, _, _, _, _ in await Task.yield() }
      .step("six", one, one, one, one, one, one) { _, _, _, _, _, _, _ in await Task.yield() }
      .spend(cents: cents())
    let kinds = built.steps.kinds
    #expect(kinds.map(\.name) == ["pay"] + arities + ["spend"])
    #expect(kinds.map(\.awaits) == [false] + Array(repeating: true, count: 7) + [false])
    #expect(kinds.map(\.takes) == ["(Int64)"] + takenByArity + ["(Int64)"])
  }

  @Test func aHandWrittenStepAmongTypedOnesRunsAndPinsByItsName() async throws {
    let built = PurseSteps(steps: steps { Purse() }).pay(cents())
      .step("clear") { purse in purse.cents = -1 }
    #expect(
      try await failure(
        forAll(built.steps.invariant("never in debt") { purse in purse.cents >= 0 })
      )
      .contains("pin it: .example(step(\"clear\"))  // typed pins come from @StepBuilder"))
  }
}
