import Testing

@testable import Proptastic

/// One thing done to a purse, as a value: what steps as records draw.
enum Errand {
  case pay(cents: Int64)
  case spend(cents: Int64)
  case empty

  /// Does it to `purse`, its spending unchecked, so it can go into debt.
  func apply(to purse: inout Purse) {
    switch self {
    case .pay(let cents): purse.cents += cents
    case .spend(let cents): purse.cents -= cents
    case .empty: purse.cents = 0
    }
  }
}

/// Paying, spending, or emptying the purse.
func errands() -> some Domain<Errand> {
  oneOf(
    cents().map { cents in Errand.pay(cents: cents) },
    cents().map { cents in Errand.spend(cents: cents) },
    elements(Errand.empty))
}

/// A purse whose steps are errands, never in debt.
func errandPurse() -> Steps<Purse> {
  steps(Purse.init, errands()) { purse, errand in errand.apply(to: &purse) }
    .invariant("never in debt") { purse in purse.cents >= 0 }
}

/// A step that's a struct of its own.
struct Spend {
  let cents: Int64
}

@Suite struct RecordStepsTests {
  @Test func aRecordStepIsShownAsItsValueAndPinnedAsItWithNoNote() async throws {
    #expect(
      try await failure(forAll(errandPurse())) == """
        invariant "never in debt" broke after step 1: spend(cents: 1)

        aRecordStepIsShownAsItsValueAndPinnedAsItWithNoNote() failed after 1 try (seed 0x5eed)
          shrunk steps: 1. spend(cents: 1)
                pin it: .example(Errand.spend(cents: 1 as Int64))
        """)
  }

  @Test func pinnedRecordsReplayInOrder() async throws {
    let pinned = forAll(errandPurse())
      .example(Errand.pay(cents: 2), Errand.empty, Errand.spend(cents: 1))
      .tries(0)
    let report = try await failure(pinned)
    #expect(report.hasPrefix("invariant \"never in debt\" broke after step 3: spend(cents: 1)\n"))
    #expect(report.contains("failed on example 1 of 1"))
  }

  @Test func passingRecordsPass() async {
    let pinned = forAll(errandPurse()).example(Errand.pay(cents: 2)).tries(0)
    #expect(await failures(pinned).isEmpty)
  }

  @Test func aCaseWithNoPayloadIsNamedWithItsType() throws {
    let said = recordSaid(Errand.empty)
    #expect(said.shown.flat == "empty" && !said.byName)
    #expect(try #require(said.source).flat == "Errand.empty")
  }

  @Test func aStructRecordIsWrittenAsItIs() throws {
    let said = recordSaid(Spend(cents: 3))
    #expect(try #require(said.source).flat == "Spend(cents: 3 as Int64)")
  }

  @Test func aRecordOfAnotherTypeIsRefused() async throws {
    let wrong = forAll(errandPurse()).example(Spend(cents: 3)).tries(0)
    #expect(try await failure(wrong).hasPrefix("proptastic: step \"step\" takes (Errand)"))
  }

  @Test func recordsArentStepsByName() async throws {
    let wrong = forAll(purse()).example(Errand.empty).tries(0)
    #expect(
      try await failure(wrong) == """
        proptastic: an example of these steps is step(name, arguments…), such as \
        step("deposit", "alice", 1 as Int64): empty
        """)
  }

  @Test func aRecordStepsPreconditionIsTheRecordsOwn() async throws {
    let guarded = errandPurse().when { purse in purse.cents > 0 }
    #expect(
      try await failure(forAll(guarded))
        == "proptastic: a record step's precondition is the record's own: skip it in the step")
  }
}
