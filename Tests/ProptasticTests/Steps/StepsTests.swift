import Testing

@testable import Proptastic

/// A purse: what's in it, and what was paid in.
struct Purse {
  var cents: Int64 = 0
  var paidIn: Int64 = 0
}

/// What a step pays or spends.
func cents() -> some Domain<Int64> {
  integers(Int64.self).atLeast(1).atMost(100)
}

/// A purse that pays in and spends, its spending unchecked, so it can go into debt.
func purse() -> Steps<Purse> {
  steps { Purse() }
    .step("pay", cents()) { purse, cents in
      purse.cents += cents
      purse.paidIn += cents
    }
    .step("spend", cents()) { purse, cents in purse.cents -= cents }
    .invariant("never in debt") { purse in purse.cents >= 0 }
}

/// A purse whose spending is taken only when it holds `atLeast`, counting the spending taken.
func spending(from atLeast: Int64, _ taken: Seen) -> Steps<Purse> {
  steps { Purse() }
    .step("pay", cents()) { purse, cents in purse.cents += cents }
    .step("spend", cents()) { purse, cents in
      taken.add("spend")
      purse.cents -= cents
    }
    .when { purse in purse.cents >= atLeast }
    .invariant("never in debt") { purse in purse.cents >= 0 }
}

/// What the stateful test of `stateful`, seeded 0x5eed, reports.
func failures<S>(_ stateful: StatefulProperty<S>) async -> [String] {
  await reported { reporting in await stateful.seed(0x5eed).check(reporting: reporting) }
}

/// What the stateful test of `stateful`, seeded 0x5eed, reports: its one failure.
func failure<S>(_ stateful: StatefulProperty<S>) async throws -> String {
  try #require(await failures(stateful).only)
}

/// An error a step throws, saying what it is.
struct TooMuch: Error, CustomStringConvertible {
  let cents: Int64
  var description: String { "\(cents) is too much" }
}

@Suite struct StepsTests {
  @Test func aBrokenInvariantShrinksToTheFewestStepsAndPinsThem() async throws {
    #expect(
      try await failure(forAll(purse())) == """
        invariant "never in debt" broke after step 1: spend(1)

        aBrokenInvariantShrinksToTheFewestStepsAndPinsThem() failed after 2 tries (seed 0x5eed)
          shrunk steps: 1. spend(1)
                pin it: .example(step("spend", 1 as Int64))  // typed pins come from @StepBuilder
        """)
  }

  @Test func aBugThatNeedsTwoStepsKeepsBoth() async throws {
    let twice = steps { Purse() }
      .step("pay", integers(Int64.self).atLeast(1).atMost(60)) { purse, cents in
        purse.cents += cents
      }
      .step("spend", cents()) { purse, cents in
        try assume(cents <= purse.cents)
        purse.cents -= cents
      }
      .invariant("at most a dollar") { purse in purse.cents <= 100 }
    #expect(
      try await failure(forAll(twice)) == """
        invariant "at most a dollar" broke after step 2: pay(60)

        aBugThatNeedsTwoStepsKeepsBoth() failed after 16 tries (seed 0x5eed)
          shrunk steps:
            1. pay(41)
            2. pay(60)
          pin it:
            .example(step("pay", 41 as Int64), step("pay", 60 as Int64))
            // typed pins come from @StepBuilder
        """)
  }

  @Test func aStepWhosePreconditionDoesntHoldIsSkippedAndIsntListed() async throws {
    let taken = Seen()
    #expect(await failures(forAll(spending(from: 100, taken)).tries(50)).isEmpty)
    #expect(!taken.all.isEmpty)
    let pinned = forAll(spending(from: 5, taken)).tries(0)
      .example(step("spend", 5 as Int64), step("pay", 5 as Int64), step("spend", 5 as Int64))
      .example(
        step("spend", 1 as Int64), step("pay", 5 as Int64), step("pay", 5 as Int64),
        step("spend", 11 as Int64))
    #expect(
      try await failure(pinned) == """
        invariant "never in debt" broke after step 3: spend(11)

        aStepWhosePreconditionDoesntHoldIsSkippedAndIsntListed() failed on example 2 of 2
          steps:
            1. pay(5)
            2. pay(5)
            3. spend(11)
        """)
  }

  @Test func aStepThatAssumesWhatDoesntHoldIsSkippedAndARunCountsAsATry() async {
    let starts = Seen()
    let careful = steps { () -> Purse in
      starts.add("start")
      return Purse()
    }
    .step("spend", cents()) { purse, cents in
      try assume(purse.cents >= cents)
      purse.cents -= cents
    }
    .invariant("never in debt") { purse in purse.cents >= 0 }
    #expect(
      await failures(forAll(careful).tries(20).allow("nondeterministic", "it counts its tries"))
        .isEmpty)
    #expect(starts.all.count == 20)
  }

  @Test func everyInvariantIsCheckedAtTheStart() async throws {
    let indebted = steps { Purse(cents: -1) }
      .step("pay", cents()) { purse, cents in purse.cents += cents }
      .invariant("paid in") { purse in purse.paidIn >= 0 }
      .invariant("never in debt") { purse in purse.cents >= 0 }
    #expect(
      try await failure(forAll(indebted)) == """
        invariant "never in debt" broke at the start

        everyInvariantIsCheckedAtTheStart() failed after 1 try (seed 0x5eed)
          shrunk steps: (none: it failed at the start)
                pin it: .example()
        """)
  }

  @Test func anIssueAStepRecordsFailsItAndAnErrorItThrowsThrew() async throws {
    let recording = steps { Purse() }
      .step("spend", cents()) { purse, cents in #expect(cents <= purse.cents) }
    #expect(
      try await failure(forAll(recording)).hasPrefix(
        "Expectation failed: (cents → 1) <= (purse.cents → 0)\nstep 1 failed: spend(1)\n\n"))
    let throwing = steps { Purse() }
      .step("spend", cents()) { purse, cents in
        if cents > purse.cents { throw TooMuch(cents: cents) }
      }
    #expect(
      try await failure(forAll(throwing)).hasPrefix(
        "TooMuch: 1 is too much\nstep 1 threw: spend(1)\n\n"))
  }

  @Test func theStateIsShownAfterTheLastStepWhereItHasAText() async throws {
    let shown = steps { Int64(0) }
      .step("spend", cents()) { purse, cents in purse -= cents }
      .invariant("never in debt") { purse in purse >= 0 }
    #expect(try await failure(forAll(shown)).contains("  shrunk steps: 1. spend(1)    ← -1\n"))
    #expect(!(try await failure(forAll(purse()))).contains("←"))
  }

  @Test func aFailingExampleSaysWhichAndPinsNothing() async throws {
    let pinned = forAll(purse()).tries(0)
      .example(step("pay", 1 as Int64))
      .example(step("pay", 2 as Int64), step("spend", 3 as Int64))
    #expect(
      try await failure(pinned) == """
        invariant "never in debt" broke after step 2: spend(3)

        aFailingExampleSaysWhichAndPinsNothing() failed on example 2 of 2
          steps:
            1. pay(2)
            2. spend(3)
        """)
  }

  @Test func aStepTakesEachOfItsArgumentsOrNone() async throws {
    let ledger = steps { [String: Int64]() }
      .step("deposit", cents(), cents()) { ledger, paid, spent in
        ledger["alice", default: 0] += paid - spent
      }
      .step("clear") { ledger in ledger = [:] }
      .invariant("never in debt") { ledger in ledger.values.allSatisfy { cents in cents >= 0 } }
    let pinned = forAll(ledger).tries(0)
      .example(step("clear"), step("deposit", 1 as Int64, 2 as Int64))
    #expect(
      try await failure(pinned) == """
        invariant "never in debt" broke after step 2: deposit(1, 2)

        aStepTakesEachOfItsArgumentsOrNone() failed on example 1 of 1
          steps:
            1. clear()
            2. deposit(1, 2)    ← ["alice": -1]
        """)
  }
}

/// A stateful test's public `check` records its report as an issue of the running test, at the
/// property's line.
@Suite struct StepsReportedAsAnIssueTests {
  @Test func aFailureIsAnIssueOfTheRunningTestAtThePropertysLine() async {
    let spent = forAll(purse(), filePath: outsideAnyPackage).example(step("spend", 1 as Int64))
    let here = SourceLocation(
      fileID: #fileID, filePath: outsideAnyPackage, line: #line - 2, column: 1)
    await withKnownIssue {
      await spent.check()
    } matching: { issue in
      issue.sourceLocation == here
        && issue.comments.first?.rawValue.contains("failed on example 1 of 1") == true
    }
  }
}
