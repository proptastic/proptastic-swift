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

/// A byte and a byte up to 99, as `ended` takes them from `start`, failing there and where `fails`
/// says.
private func unlike(
  _ start: [UInt64], failing fails: @escaping ([UInt8]) -> Bool
) async -> Ended {
  let draw = { (source: Source) in
    [source.draw(byte, in: .draw), source.draw(byte.atMost(99), in: .draw)]
  }
  return await ended(start, draw) { pair in pair.map(UInt64.init) == start || fails(pair) }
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

  /// A long list has very many pairs, so a turn that none of them helps stops at its share, and the
  /// rest of the budget is still there for the passes after it.
  @Test func aTurnOfMovingAmountsStopsAtItsShare() async {
    let ones = Source.spanned(Array(repeating: Choice(value: 1, bound: 255), count: 200))
    _ = bytes(200)(ones)
    let shrinker = Shrinker(ones.typed, budget: 2_000) { _ in nil }
    await shrinker.moveAmounts()
    #expect(shrinker.runs == 100)
    #expect(shrinker.budget == 2_000)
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
    // Nothing to swap: its last fifteen runs trade one for one, or delete one and move another.
    #expect(await ends([2, 5, 9]) == Ended(value: [2, 5, 9], runs: 22, steps: 0))
  }

  @Test func numbersUnderUnlikeBoundsTradeOneNotAnAmount() async {
    // As a date's day and its zone do: no more than one or two moves, and no place is swapped.
    let end = await unlike([60, 40]) { pair in pair[0] + pair[1] == 100 }
    #expect(end == Ended(value: [59, 41], runs: 2, steps: 1))
  }

  /// A number goes to 0 as a later one goes up by one; else down by one, that up by one or two.
  @Test func aNumberIsLoweredAsALaterOneIsRaised() async {
    let to = { (start: [UInt64], other: [UInt8]) in await unlike(start) { $0 == other } }
    #expect(await to([7, 3], [0, 4]) == Ended(value: [0, 4], runs: 1, steps: 1))
    #expect(await to([7, 3], [6, 4]) == Ended(value: [6, 4], runs: 2, steps: 1))
    #expect(await to([7, 3], [6, 5]) == Ended(value: [6, 5], runs: 3, steps: 1))
    #expect(await to([2, 3], [1, 5]) == Ended(value: [1, 5], runs: 3, steps: 1))
    // One lower than 1 is 0, which goes with one more alone, and nothing is lower than 0.
    #expect(await to([1, 3], [0, 5]) == Ended(value: [1, 3], runs: 3, steps: 0))
    #expect(await to([0, 3], [0, 4]) == Ended(value: [0, 3], runs: 2, steps: 0))
  }

  @Test func aChoiceIsRaisedNoFurtherThanItsBound() async {
    // One from its bound, 99: by one, never by two.
    let to = { (start: [UInt64], other: [UInt8]) in await unlike(start) { $0 == other } }
    #expect(await to([7, 98], [9, 9]) == Ended(value: [7, 98], runs: 4, steps: 0))
    #expect(await to([7, 99], [9, 9]) == Ended(value: [7, 99], runs: 2, steps: 0))
    #expect(await to([7, 97], [6, 99]) == Ended(value: [6, 99], runs: 3, steps: 1))
  }

  /// A run of choices goes as one after it moves by one, down before up.
  @Test func aRunGoesAsAChoiceAfterItMovesByOne() async {
    // The first number deleted, the next is the first, and the last is drawn at its simplest.
    let to = { (start: [UInt64], other: [UInt8]) in await unlike(start) { $0 == other } }
    #expect(await to([50, 40], [39, 0]) == Ended(value: [39, 0], runs: 4, steps: 1))
    #expect(await to([50, 40], [41, 0]) == Ended(value: [41, 0], runs: 5, steps: 1))
    // An element with its flag, where the number left goes up.
    let up = await ended(choices([5, 7]), list, failing: { [[5, 7], [8]].contains($0) })
    #expect(up.value == [8] && up.steps == 1)
  }

  @Test func theLongestRunGoesFirst() async {
    // Four numbers go as the last goes up, or one as the next does: the four go.
    let fails: [[UInt8]] = [[8, 1, 2, 3, 4], [5, 0, 0, 0, 0], [2, 2, 3, 4, 0]]
    let four = await ended([8, 1, 2, 3, 4], budget: 400, bytes(5), failing: fails.contains)
    #expect(four.value == [5, 0, 0, 0, 0] && four.steps == 1)
  }

  @Test func aChoiceAfterADeletedRunMayPassItsOldBound() async {
    // Its bound was 99, and is 255 once the number before it goes.
    let past = await unlike([200, 99]) { pair in pair == [100, 0] }
    #expect(past.value == [100, 0] && past.steps == 1)
  }

  @Test func noEdgeIsDrawnWhereAChoiceIsDeleted() async {
    // Any text fails, and "-" takes fewer choices than "0", as it's an edge.
    let text = { (source: Source) in Array(source.draw(numerals(), in: .draw).utf8) }
    let any = await ended([0, 0, 0], budget: 400, text, failing: { _ in true })
    #expect(any.value == Array("0".utf8) && any.steps == 0)
    // Nor after a draw that stays as it was.
    let after = { (source: Source) in [source.draw(byte, in: .draw)] + text(source) }
    let five = await ended([5, 0, 0, 0], budget: 400, after, failing: { value in value[0] == 5 })
    #expect(five.value == [5] + Array("0".utf8) && five.steps == 0)
  }

  @Test func aChoiceAfterADeletedRunNeverWraps() async {
    // The largest choice has none higher, and 0 none lower.
    let most = Typed(choices: [0, .max].map { value in Choice(value: value, bound: .max) })
    let least = Typed(choices: [0, 0].map { value in Choice(value: value, bound: .max) })
    for start in [most, least] {
      let test = ShrinkTest.failing { _ in nil }
      #expect(await together(start, budget: 100, seeing: test).runs == 1)
    }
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
    // Every pass before these tried that: its first four runs are swaps.
    let zeros = await ended(choices([0, 0]), list, failing: { value in value == [0, 0] })
    #expect(zeros == Ended(value: [0, 0], runs: 24, steps: 0))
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
