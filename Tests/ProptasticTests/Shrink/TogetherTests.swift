import Testing

@testable import Proptastic

/// What changing two places at once takes the bytes `start` to, drawn by `draw`, each candidate
/// failing where `fails` says: the value it ends at, its runs and its steps.
private func ended(
  _ start: [UInt64], budget: Int = 100, _ draw: @escaping (Source) -> [UInt8],
  failing fails: @escaping ([UInt8]) -> Bool
) async -> Ended {
  let begin = Source.spanned(start.map { value in Choice(value: value, bound: .max) })
  #expect(fails(draw(begin)))
  let test = ShrinkTest.failing { candidate in
    // Replaying one past its bound would clamp it, and hide it.
    #expect(candidate.allSatisfy { choice in choice.value <= choice.bound })
    let source = Source.spanned(candidate)
    return fails(draw(source)) ? source.typed : nil
  }
  let shrunk = await together(begin.typed, budget: budget, seeing: test)
  let value = draw(.replay(shrunk.choices.choices))
  return Ended(value: value, runs: shrunk.runs, steps: shrunk.steps)
}

private struct Ended: Equatable {
  let value: [UInt8]
  let runs: Int
  let steps: Int
}

private var byte: Integers<UInt8> { integers(UInt8.self) }

private func list(_ source: Source) -> [UInt8] { source.draw(lists(byte), in: .draw) }

/// The choices a list of `values` draws: each a flag and the byte, then the flag that ends it.
private func choices(_ values: [UInt8]) -> [UInt64] {
  values.flatMap { value in [1, UInt64(value)] } + [0]
}

/// As many bytes as said, each a draw of its own.
private func bytes(_ count: Int) -> (Source) -> [UInt8] {
  { source in (0..<count).map { _ in source.draw(byte, in: .draw) } }
}

@Suite struct TogetherTests {
  @Test func anElementGoesWithTheNumbersPastItLowered() async {
    let ends = { (start: [UInt8], other: [UInt8]) in
      await ended(choices(start), list, failing: { value in value == start || value == other })
    }
    // All the numbers at once, then each alone.
    #expect(await ends([0, 5, 4], [4, 3]) == Ended(value: [4, 3], runs: 1, steps: 1))
    #expect(await ends([7, 5, 4], [5, 3]) == Ended(value: [5, 3], runs: 3, steps: 1))
    // A later element, with a number before it.
    #expect(await ends([7, 0, 4], [6, 4]) == Ended(value: [6, 4], runs: 3, steps: 1))
  }

  @Test func anAmountMovesToTheNextNumber() async {
    let sum = { (pair: [UInt8]) in Int(pair[0]) + Int(pair[1]) == 100 }
    let all = await ended([40, 60], bytes(2), failing: sum)
    #expect(all == Ended(value: [0, 100], runs: 1, steps: 1))
    // An odd amount leaves one, as twos keep a number's sign; as much as fails, not all.
    let odd = await ended([41, 59], bytes(2), failing: sum)
    #expect(odd == Ended(value: [1, 99], runs: 1, steps: 1))
    let some = await ended([40, 60], bytes(2), failing: { pair in pair[0] >= 7 && sum(pair) })
    #expect(some == Ended(value: [8, 92], runs: 6, steps: 3))
    // By one, where that's all there is.
    let byOne = await ended([1, 60], bytes(2), failing: { [[1, 60], [0, 61]].contains($0) })
    #expect(byOne == Ended(value: [0, 61], runs: 1, steps: 1))
    // An amount past the next one's bound stops at it.
    let atBound = await ended([9, 250], bytes(2), failing: { $0 == [9, 250] || $0[1] == 255 })
    #expect(atBound == Ended(value: [1, 255], runs: 1, steps: 1))
  }

  @Test func neighbouringRunsSwapWhereThatPutsTheSmallerFirst() async {
    let ends = { (start: [UInt64]) in
      await ended(start, bytes(3), failing: { value in value.sorted() == [2, 5, 9] })
    }
    // One number past the two before it, and the last two alone.
    #expect(await ends([5, 9, 2]) == Ended(value: [2, 5, 9], runs: 13, steps: 1))
    #expect(await ends([2, 9, 5]) == Ended(value: [2, 5, 9], runs: 5, steps: 1))
    #expect(await ends([2, 5, 9]) == Ended(value: [2, 5, 9], runs: 7, steps: 0))
  }

  @Test func numbersUnderUnlikeBoundsStayApart() async {
    // As a date's day and its zone do: neither an amount nor a place is traded.
    let unlike = { (source: Source) in
      [source.draw(byte, in: .draw), source.draw(byte.atMost(99), in: .draw)]
    }
    let apart = await ended([60, 40], unlike, failing: { $0[0] + $0[1] == 100 })
    #expect(apart == Ended(value: [60, 40], runs: 0, steps: 0))
  }

  @Test func theFirstStepEndsTheMoves() async {
    // The last two could swap next, but every other pass goes first; by twos, then by one.
    let sum = { (three: [UInt8]) in three.map(Int.init).reduce(0, +) == 100 }
    for start in [[10, 60, 30], [1, 69, 30]] as [[UInt64]] {
      let one = await ended(start, bytes(3), failing: sum)
      #expect(one == Ended(value: [0, 70, 30], runs: 1, steps: 1))
    }
  }

  @Test func aMoveLooksAtNoMoreThan400Candidates() async {
    // Deleting any of the nines is one candidate, but each is looked at: 20 times 21.
    let start = [UInt8](repeating: 9, count: 20) + [5]
    let eights = [UInt8](repeating: 8, count: 20)
    let same = { (value: [UInt8]) in value == start || value == eights }
    let kept = await ended(choices(start), budget: 2000, list, failing: same)
    #expect(kept.value == start && kept.steps == 0)
  }

  @Test func anElementAloneIsNotDeletedWithNothingToLower() async {
    // Every pass before these tried that: its four runs are swaps.
    let zeros = await ended(choices([0, 0]), list, failing: { value in value == [0, 0] })
    #expect(zeros == Ended(value: [0, 0], runs: 4, steps: 0))
  }

  @Test func nothingRunsPastTheBudget() async {
    let nines = [UInt8](repeating: 9, count: 40)
    let same = { (value: [UInt8]) in value == nines }
    let five = await ended(choices(nines), budget: 5, list, failing: same)
    #expect(five == Ended(value: nines, runs: 5, steps: 0))
    // A long input has more pairs than the moves' own limit.
    let most = await ended(choices(nines), budget: 2000, list, failing: same)
    #expect(most == Ended(value: nines, runs: 400, steps: 0))
  }
}
