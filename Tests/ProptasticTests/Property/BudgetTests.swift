import Foundation
import Testing

@testable import Proptastic

/// A stopwatch each read of which is a second after the one before, the first a second in: no
/// test waits on the wall clock.
final class Ticking: @unchecked Sendable {
  private let lock = NSLock()
  private var reads: Int64 = 0

  /// The stopwatch that reads it.
  var stopwatch: Stopwatch { Stopwatch { { self.read() } } }

  private func read() -> Duration {
    lock.withLock {
      reads += 1
      return .seconds(reads)
    }
  }
}

/// What a run said, where it said it: its issues, its pass's lines, and its warnings.
struct Heard {
  var issues: [String]
  var lines: [String]
  var notes: [String]
}

@Suite struct BudgetTests {
  /// What `body` says through the `Reporting` it's given, under a ticking stopwatch.
  func said(_ body: (Reporting) async -> Void) async -> Heard {
    let (issues, lines, notes) = (Seen(), Seen(), Seen())
    await Stopwatch.$current.withValue(Ticking().stopwatch) {
      await body(Reporting(say: issues.add, tell: lines.add, warn: notes.add))
    }
    return Heard(issues: issues.all, lines: lines.all, notes: notes.all)
  }

  /// What `property` says under `launch`, checking `body`.
  func checked(
    _ property: Property<UInt64>, _ launch: Launch, _ body: @escaping (UInt64) throws -> Void
  ) async -> Heard {
    await said { reporting in await property.check(reporting: reporting, launch: launch, body) }
  }

  /// `budget` as `PROPTASTIC_BUDGET` says it.
  func budgeted(_ budget: String) -> Launch { ["PROPTASTIC_BUDGET": budget] }

  @Test func aBudgetIsSpentOnceTheTimeIsPastIt() {
    let budget = Duration.seconds(2)
    #expect(!Budget.spent(budget, after: .milliseconds(1_999)))
    #expect(!Budget.spent(budget, after: .seconds(2)))
    #expect(Budget.spent(budget, after: .milliseconds(2_001)))
    #expect(!Budget.spent(nil, after: .seconds(Int64.max)))
  }

  @Test func aBudgetIsSaidAsJavaAndRustSayIt() {
    #expect(Budget.said(.seconds(2)) == "2s")
    #expect(Budget.said(.seconds(120)) == "120s")
    #expect(Budget.said(.milliseconds(1_500)) == "1500ms")
    #expect(Budget.said(.milliseconds(1_999)) == "1999ms")
    #expect(Budget.said(.zero) == "0s")
  }

  @Test func theTriesStopOnceTheBudgetIsPastAndThePassSaysSo() async {
    let tries = Seen()
    let said = await checked(forAll(Digits()).tries(1_000), budgeted("2s")) { digit in
      tries.add("\(digit)")
    }
    #expect(said.issues.isEmpty)
    #expect(tries.all.count == 2)
    #expect(
      said.notes == [
        "proptastic: theTriesStopOnceTheBudgetIsPastAndThePassSaysSo() passed 2 of 1,000 tries "
          + "before its budget of 2s ran out"
      ])
  }

  @Test func aPassWhoseTriesEndFirstSaysNothingOfItsBudget() async {
    let tries = Seen()
    let said = await checked(
      forAll(Digits()).tries(3).allow("nondeterministic", "it counts its tries"), budgeted("3s")
    ) { digit in
      tries.add("\(digit)")
    }
    #expect(tries.all.count == 3)
    #expect(said.issues.isEmpty && said.notes.isEmpty)
  }

  @Test func aRunWithNoBudgetMakesEveryTry() async {
    let tries = Seen()
    let said = await checked(
      forAll(Digits()).tries(5).allow("nondeterministic", "it counts its tries"), [:]
    ) { digit in tries.add("\(digit)") }
    #expect(tries.all.count == 5)
    #expect(said.notes.isEmpty)
  }

  /// Decision 213: a pass has always checked something.
  @Test func aBudgetSpentBeforeTheFirstTryStillRunsIt() async {
    let said = await checked(forAll(Digits()), budgeted("0s")) { _ in
      #expect(Bool(false), "always fails")
    }
    #expect(said.issues.only?.contains("after 1 try") == true)
    #expect(said.notes.isEmpty)
  }

  @Test func aDiscardedTryIsNotTheOneABudgetLeaves() async {
    let tries = Seen()
    let said = await checked(
      forAll(Digits()).allow("nondeterministic", "it counts its tries"), budgeted("0s")
    ) { digit in
      tries.add("\(digit)")
      try assume(tries.all.count > 3)
    }
    #expect(tries.all.count == 4)
    #expect(said.issues.isEmpty)
  }

  @Test func aBudgetThatRunsOutBeforeAFailureIsFoundPasses() async {
    let said = await checked(forAll(Digits()).seed(0x5eed), budgeted("0s")) { _ in }
    #expect(said.issues.isEmpty)
    #expect(
      said.notes == [
        "proptastic: aBudgetThatRunsOutBeforeAFailureIsFoundPasses() passed 1 of 100 tries "
          + "before its budget of 0s ran out"
      ])
  }

  /// The steps have a bug that this seed's first try, the one that runs, doesn't reach.
  @Test func aStatefulTestsRunsStopOnTheBudget() async {
    let said = await said { reporting in
      await forAll(purse()).seed(1).check(reporting: reporting, launch: budgeted("0s"))
    }
    #expect(said.issues.isEmpty)
    #expect(
      said.notes == [
        "proptastic: aStatefulTestsRunsStopOnTheBudget() passed 1 of 1,000 tries before its "
          + "budget of 0s ran out"
      ])
  }

  @Test func stepsOnThreadsStopOnTheBudget() async {
    let said = await said { reporting in
      await forAll(tallies()).threads(2).seed(3).check(
        reporting: reporting, launch: budgeted("0s"))
    }
    #expect(said.issues.isEmpty)
    #expect(
      said.notes.only?.hasPrefix("proptastic: stepsOnThreadsStopOnTheBudget() passed 1 of") == true)
  }

  @Test func theEventAndTheManifestSayTheBudget() async throws {
    let package = try Package()
    let said = await said { reporting in
      await forAll(Digits()).seed(0x5eed).tries(20).check(
        reporting: reporting, keeping: package.origin, launch: budgeted("1500ms")
      ) { _ in }
    }
    #expect(said.notes.count == 1)
    let event = try package.event()
    #expect(event["tries"] as? Int == 1)
    #expect(event["budget"] as? String == "1500ms")
    #expect(package.manifest?.only?.budget == "1500ms")
    #expect(
      package.events.only?.contains(#""profile":"local","budget":"1500ms","statistics""#) == true)
  }

  @Test func anEventWhoseTriesEndedFirstHasNoBudget() async throws {
    let package = try Package()
    _ = await said { reporting in
      await forAll(Digits()).tries(2).check(
        reporting: reporting, keeping: package.origin, launch: budgeted("1m")
      ) { _ in }
    }
    let event = try package.event()
    #expect(event["tries"] as? Int == 2)
    #expect(event["budget"] == nil)
    #expect(package.manifest?.only?.budget == "60s")
  }

  @Test func aRandomPassCutByItsBudgetGivesNoHint() async {
    let said = await checked(forAll(Digits()).tries(100), budgeted("50s")) { _ in }
    #expect(said.lines.isEmpty)
    #expect(
      said.notes == [
        "proptastic: aRandomPassCutByItsBudgetGivesNoHint() passed 50 of 100 tries before its "
          + "budget of 50s ran out"
      ])
  }

  @Test func anExhaustivePassCutByItsBudgetSaysNotThatItRanEveryValue() async {
    let said = await checked(forAll(Digits()).exhaustively(), budgeted("3s")) { _ in }
    #expect(said.lines.isEmpty)
    #expect(
      said.notes == [
        "proptastic: anExhaustivePassCutByItsBudgetSaysNotThatItRanEveryValue() passed 3 of 10 "
          + "tries before its budget of 3s ran out"
      ])
  }

  @Test func everyValueRunWithSomeDiscardedIsNoBudgetsDoing() async {
    let said = await checked(forAll(Digits()).exhaustively(), budgeted("1h")) { digit in
      try assume(digit != 9)
    }
    #expect(said.notes.isEmpty)
    #expect(
      said.lines == [
        "everyValueRunWithSomeDiscardedIsNoBudgetsDoing() passed all 9 ways it draws · 1 "
          + "discarded"
      ])
  }
}
