import Foundation
import Testing

@testable import Proptastic

/// What `property` said, its warnings among it, checking `body`, under `launch`.
func heard(
  _ property: Property<UInt64>, launch: Launch = [:], _ body: @escaping (UInt64) throws -> Void
) async -> Heard {
  let (issues, lines, notes) = (Seen(), Seen(), Seen())
  let reporting = Reporting(say: issues.add, tell: lines.add, warn: notes.add)
  await property.check(reporting: reporting, launch: launch, body)
  return Heard(issues: issues.all, lines: lines.all, notes: notes.all)
}

/// A check that passes on each value the first time and fails on it after: an earlier try's
/// state left behind.
func onceEach() -> (UInt64) throws -> Void {
  let seen = Seen()
  return { number in
    #expect(!seen.all.contains("\(number)"))
    seen.add("\(number)")
  }
}

@Suite struct NondeterministicTests {
  @Test func aTryThatFailsWhenRunAgainIsWarnedOfAndThePassStands() async {
    let said = await heard(forAll(Wide()).seed(0x5eed), onceEach())
    #expect(said.issues.isEmpty)
    #expect(
      said.notes == [
        """
        proptastic: aTryThatFailsWhenRunAgainIsWarnedOfAndThePassStands() ran differently from \
        the same choices (seed 0x5eed)
          ! nondeterministic: try 6 passed, then failed when run again from the same choices
          ! look for a Dictionary's or Set's order, the clock, threads of its own, or state an \
        earlier try left
          ! or say why it's fine: .allow("nondeterministic", "…")
        """
      ])
  }

  @Test func anAllowedRunIsntRunAgain() async {
    let allowed = forAll(Wide()).seed(0x5eed).allow("nondeterministic", "it counts its tries")
    let said = await heard(allowed, onceEach())
    #expect(said.issues.isEmpty && said.notes.isEmpty)
  }

  @Test func aRunWhoseBudgetRanOutIsntRunAgain() async {
    let said = await Stopwatch.$current.withValue(Ticking().stopwatch) {
      await heard(forAll(Wide()).seed(0x5eed), launch: ["PROPTASTIC_BUDGET": "5s"], onceEach())
    }
    #expect(said.notes.count == 1)
    #expect(said.notes.first?.contains("before its budget of 5s ran out") == true)
  }

  /// What every fourth call throws.
  struct Fourth: Error {}

  @Test func aShrinkCandidateThatDoesSomethingElseWhenRunAgainIsWarnedOf() async throws {
    let calls = Seen()
    let said = await heard(forAll(Wide()).seed(0x5eed)) { number in
      calls.add("")
      if calls.all.count % 4 == 0 { throw Fourth() }
      #expect(number < 1_000)
    }
    #expect(said.issues.count == 1)
    #expect(
      said.notes == [
        """
        proptastic: aShrinkCandidateThatDoesSomethingElseWhenRunAgainIsWarnedOf() ran differently \
        from the same choices (seed 0x5eed)
          ! nondeterministic: a candidate while shrinking failed, then failed otherwise when run \
        again from the same choices
          ! look for a Dictionary's or Set's order, the clock, threads of its own, or state an \
        earlier try left
          ! or say why it's fine: .allow("nondeterministic", "…")
        """
      ])
  }

  @Test func asManyTriesAreKeptToRunAgainHoweverManyRan() {
    func kept(of count: Int) -> [Int] {
      var tries = Spaced<Int>()
      for number in 0..<count { tries.add(number) }
      return tries.kept
    }
    #expect(kept(of: 1_000) == Array(0..<1_000))
    #expect(kept(of: 1_001) == Array(stride(from: 0, to: 1_001, by: 2)))
    #expect(kept(of: 2_000) == Array(stride(from: 0, to: 2_000, by: 2)))
    #expect(kept(of: 2_001) == Array(stride(from: 0, to: 2_001, by: 4)))
    #expect(kept(of: 100_000) == Array(stride(from: 0, to: 100_000, by: 128)))
  }

  @Test func theTriesRunAgainAreSpreadEvenlyEachInTheMiddleOfItsShare() {
    #expect(spread(100) == [5, 15, 25, 35, 45, 55, 65, 75, 85, 95])
    #expect(spread(3) == [0, 1, 2])
    #expect(spread(0).isEmpty)
    #expect(spread(25) == [1, 3, 6, 8, 11, 13, 16, 18, 21, 23])
  }

  @Test func twoRunsDifferUnlessBothPassedOrFailedAlike() {
    let thrown = Fault(message: "x", kind: .thrown(type: "E"))
    let other = Fault(message: "x", kind: .thrown(type: "F"))
    #expect(differs(nil, nil) == nil)
    #expect(differs(nil, thrown) == "passed, then failed")
    #expect(differs(thrown, nil) == "failed, then passed")
    #expect(differs(thrown, thrown) == nil)
    #expect(differs(thrown, other) == "failed, then failed otherwise")
  }

  @Test func everyTenthCandidateUpToTenIsRunAgainUntilOneDiffers() {
    let candidates = RunTwice()
    let due = (1...120).filter { _ in candidates.due() }
    #expect(due == [10, 20, 30, 40, 50, 60, 70, 80, 90, 100])
    let warned = RunTwice()
    #expect(warned.differed())
    #expect(!warned.differed())
    #expect((1...10).allSatisfy { _ in !warned.due() })
  }

  @Test func aWarningSaysItsRerunLine() async throws {
    let host = Launch(
      environment: ["PROPTASTIC_SEED": "0x5eed"], arguments: ["--testing-library", "swift-testing"])
    let calls = Seen()
    let said = await heard(forAll(Wide()), launch: host) { _ in
      calls.add("")
      #expect(calls.all.count <= 100)
    }
    #expect(
      try #require(said.notes.only).contains(
        "\n  rerun: PROPTASTIC_SEED=0x5eed swift test --filter "
          + "'ProptasticTests.NondeterministicTests/aWarningSaysItsRerunLine\\('\n"))
  }

  @Test func aTryThatThrowsWhenRunAgainIsWarnedOf() async {
    let calls = Seen()
    let said = await heard(forAll(Wide()).seed(0x5eed)) { _ in
      calls.add("")
      if calls.all.count > 100 { throw Fourth() }
    }
    #expect(said.issues.isEmpty)
    #expect(said.notes.only?.contains("nondeterministic: try 6 passed, then failed") == true)
  }

  @Test func anAllowedRunsShrinkCandidatesArentRunAgain() async {
    let calls = Seen()
    let allowed = forAll(Wide()).seed(0x5eed).allow("nondeterministic", "it counts its calls")
    let said = await heard(allowed) { number in
      calls.add("")
      if calls.all.count % 4 == 0 { throw Fourth() }
      #expect(number < 1_000)
    }
    #expect(said.issues.count == 1)
    #expect(said.notes.isEmpty)
  }
}
