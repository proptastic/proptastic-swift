import Testing

@testable import Proptastic

/// Choices from `values`, each under `bound`.
func under(_ bound: UInt64, _ values: [UInt64]) -> [Choice] {
  values.map { value in Choice(value: value, bound: bound) }
}

/// Choices with no spans and no other forms, as written by hand.
func bare(_ choices: [Choice]) -> Typed { Typed(choices: choices) }

/// A span of `length` choices from 0, labelled `label`, over `choices`.
func spanned(_ label: Label, _ length: Int, _ choices: [Choice]) -> Typed {
  var recorder = Recorder()
  recorder.close(recorder.open(label, from: 0), at: length)
  return Typed(choices: choices, spans: recorder.spans(end: choices.count))
}

/// The candidates a shrink ran, each one's values.
final class Ran: @unchecked Sendable {
  var candidates: [[UInt64]] = []
}

/// `start` shrunk within `budget` runs, a candidate failing where `fails` says of its values, as
/// it was written: no draw reads it, so it keeps no spans.
func shrunkBare(
  _ start: Typed, budget: Int = shrinkBudget, seen: Ran = Ran(),
  _ fails: @escaping ([UInt64]) -> Bool
) async -> Shrunk {
  await shrink(start, budget: budget) { candidate in
    let values = candidate.map(\.value)
    seen.candidates.append(values)
    return fails(values) ? bare(candidate) : nil
  }
}

/// The trace of `start` shrunk as written: runs, steps, the choices found, and the hash of every
/// candidate's values in order.
func tracedBare(_ start: Typed, _ fails: @escaping ([UInt64]) -> Bool) async -> String {
  let seen = Ran()
  let shrunk = await shrunkBare(start, seen: seen, fails)
  let hash = fnv1a(seen.candidates.map { "\($0)" }.joined(separator: ";"))
  return "\(seen.candidates.count) \(shrunk.steps) \(Choices(shrunk.choices.choices)) \(hash)"
}

@Suite struct ShrinkerTests {
  @Test func aTryPastTheEndOfTheBestIsNoTry() async {
    let shrinker = Shrinker(bare(under(10, [3])), budget: 10) { bare($0) }
    #expect(!(await shrinker.attempt(at: 1, 0)))
    #expect((shrinker.runs, shrinker.steps) == (0, 0))
    #expect(await shrinker.attempt(at: 0, 0))
  }

  @Test func aTryOnceTheBudgetIsSpentIsNoTry() async {
    let shrinker = Shrinker(bare(under(10, [3])), budget: 1) { bare($0) }
    shrinker.runs = 1
    #expect(!(await shrinker.attempt(at: 0, 0)))
    #expect((shrinker.runs, shrinker.steps) == (1, 0))
    #expect(shrinker.current.choices.map(\.value) == [3])
  }

  @Test func shrinkingStopsWhenItsBudgetIsSpent() async {
    let start = bare(under(1000, [900, 900, 900]))
    let seen = Ran()
    let spent = await shrunkBare(start, budget: 0, seen: seen) { _ in false }
    #expect(seen.candidates.isEmpty && spent.steps == 0 && spent.choices == start)
    _ = await shrunkBare(start, budget: 5, seen: seen) { _ in false }
    #expect(seen.candidates.count == 5)
  }

  @Test(arguments: 0..<60)
  func aShrinkNeverRunsPastItsBudget(budget: Int) async {
    let shapes: [([UInt64], ([UInt64]) -> Bool)] = [
      ([900, 900, 900], { $0.reduce(0, +) >= 500 }),
      ([7, 300, 9, 41, 0, 600], { $0.count >= 3 }),
      ([999, 1, 999], { $0.first.map { $0 % 7 == 3 } ?? false }),
      ([1000, 1000, 1000, 1000], { $0.filter { $0 > 10 }.count >= 2 }),
    ]
    for (start, fails) in shapes {
      let seen = Ran()
      _ = await shrunkBare(bare(under(1000, start)), budget: budget, seen: seen, fails)
      #expect(seen.candidates.count <= budget, "\(start) at \(budget)")
    }
  }

  @Test func everyKeptCandidateIsAStep() async {
    let shrunk = await shrunkBare(bare(under(9, [9, 9]))) { _ in true }
    #expect(shrunk.choices.choices.isEmpty && shrunk.steps == 1)
  }

  @Test func aChoiceStepsDownPastValuesAFilterRejects() async {
    let shrunk = await shrunkBare(bare(under(1000, [300]))) { values in
      values.count == 1 && values[0] >= 100 && values[0] % 2 == 0
    }
    #expect(shrunk.choices.choices.map(\.value) == [100])
  }

  @Test func choicesMoreThanEightApartArentSwapped() async {
    let start = under(9, [1] + [UInt64](repeating: 0, count: 9))
    let shrunk = await shrunkBare(bare(start)) { $0.count == 10 && $0.reduce(0, +) == 1 }
    #expect(shrunk.choices.choices.map(\.value) == [0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
  }

  @Test func choicesOfDifferentBoundsArentSwappedOrLoweredTogether() async {
    let swapped = [Choice(value: 1, bound: 9), Choice(value: 0, bound: 8)]
    let notSwapped = await shrunkBare(bare(swapped)) { $0.count == 2 && $0[0] + $0[1] == 1 }
    #expect(notSwapped.choices.choices.map(\.value) == [1, 0])
    let pair = [Choice(value: 4, bound: 9), Choice(value: 4, bound: 8)]
    let notLowered = await shrunkBare(bare(pair)) { $0.count == 2 && $0[0] == $0[1] && $0[0] > 0 }
    #expect(notLowered.choices.choices.map(\.value) == [4, 4])
  }

  @Test func aPairAShorterInputNoLongerHasIsNeverLowered() async {
    let seen = Ran()
    let shrunk = await shrink(bare(under(9, [5, 1, 5]))) { candidate in
      seen.candidates.append(candidate.map(\.value))
      switch candidate.map(\.value) {
      case [5, 1, 5]: return bare(candidate)
      case [2, 1, 2]: return bare(Array(candidate[..<2]))
      default: return nil
      }
    }
    #expect(shrunk.choices.choices.map(\.value) == [2, 1])
    #expect(seen.candidates.count == 32)
  }

  @Test(arguments: [[UInt64(4)], [1], [5]])
  func aPlaceAShorterInputNoLongerHasIsNeverRead(failsAt: [UInt64]) async {
    let shrunk = await shrink(bare(under(9, [5, 9]))) { candidate in
      let values = candidate.map(\.value)
      if values == [5, 9] { return bare(candidate) }
      let truncates = values.count == 2 && values[0] == 5 && failsAt.contains(values[1])
      return truncates ? bare([candidate[0]]) : nil
    }
    #expect(shrunk.choices.choices.map(\.value) == [5])
  }
}
