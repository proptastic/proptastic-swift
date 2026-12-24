import Testing

@testable import Proptastic

/// What one pass ran from `start`, each candidate's values in turn, where none fails but those
/// `fails` names, each drawn again by `drawn` where it's given, so it keeps its spans.
func ran(
  _ start: Typed, failing fails: [[UInt64]] = [], drawn: (([Choice]) -> Typed)? = nil,
  _ pass: (Shrinker) async -> Bool
) async -> [[UInt64]] {
  let seen = Ran()
  let shrinker = Shrinker(start, budget: shrinkBudget) { candidate in
    let values = candidate.map(\.value)
    seen.candidates.append(values)
    guard fails.contains(values) else { return nil }
    return drawn?(candidate) ?? bare(candidate)
  }
  _ = await pass(shrinker)
  return seen.candidates
}

/// Whether one pass made progress from `start`, where none fails but those `fails` names.
func madeProgress(
  _ start: Typed, failing fails: [[UInt64]], drawn: (([Choice]) -> Typed)? = nil,
  _ pass: (Shrinker) async -> Bool
) async -> Bool {
  let shrinker = Shrinker(start, budget: shrinkBudget) { candidate in
    fails.contains(candidate.map(\.value)) ? drawn?(candidate) ?? bare(candidate) : nil
  }
  return await pass(shrinker)
}

/// `domain`'s draw from `text`, kept with its spans.
func drawnWithSpans<D: IntoDomain>(_ domain: D, _ text: String) throws -> Typed {
  try drawnWithSpans(domain, Choices(parsing: text).choices)
}

/// `domain`'s draw from `choices`, kept with its spans.
func drawnWithSpans<D: IntoDomain>(_ domain: D, _ choices: [Choice]) -> Typed {
  let source = Source.spanned(choices)
  _ = source.draw(domain, in: .draw)
  return source.typed
}

/// Flags and values written by hand, a flag of bound 1 before each value up to 1,000.
func flagged(_ values: [UInt64]) -> [Choice] {
  values.flatMap { value in under(1, [1]) + under(1000, [value]) } + under(1, [0])
}

@Suite struct PassTests {
  @Test func gatheringNeverDeletesAnEmptyItemWithoutSpreadingIt() async {
    let candidates = await ran(bare(flagged([600, 100, 0]))) { await $0.gatherEach() }
    #expect(candidates == [[1, 601, 1, 100, 0], [1, 700, 1, 0, 0], [1, 701, 1, 0, 0]])
  }

  @Test func anItemsFlagIsFoundPastChoicesOfBoundZero() async {
    let start = under(1, [1]) + under(0, [0]) + under(1000, [500])
    let candidates = await ran(bare(start + start + under(1, [0]))) { await $0.gatherEach() }
    #expect(candidates == [[1, 0, 1000, 0]])
  }

  @Test func aSpanPastTheChoicesIsDeletedAndZeroedAsFarAsTheyGo() async {
    let shrunk = await shrunkBare(
      spanned(.record, 12, under(9, [UInt64](repeating: 3, count: 10))), tenAlike)
    #expect(shrunk.choices.choices.map(\.value) == [UInt64](repeating: 0, count: 10))
  }

  @Test func anElementMergesWithTheNextOnesFlagFromAfterItsOwn() async throws {
    let digitLists = lists(integers(UInt32.self).atMost(9))
    let start = try drawnWithSpans(digitLists, "1/1 3/9 1/1 4/9 0/1")
    let redrawn = { (candidate: [Choice]) in drawnWithSpans(digitLists, candidate) }
    #expect(await ran(start) { await $0.mergeElements() } == [[1, 4, 0], [4, 0]])
    let merged = await ran(start, failing: [[1, 4, 0]], drawn: redrawn) { await $0.mergeElements() }
    #expect(merged == [[1, 4, 0]])
    #expect(
      await madeProgress(start, failing: [[1, 4, 0]], drawn: redrawn) { await $0.mergeElements() })
    #expect(
      await madeProgress(start, failing: [[4, 0]], drawn: redrawn) { await $0.mergeElements() })
  }

  @Test func anElementEndingInsideAnotherIsntMerged() async throws {
    let start = try drawnWithSpans(
      lists(lists(integers(UInt32.self).atMost(9))), "1/1 1/1 7/9 0/1 0/1")
    #expect(await ran(start) { await $0.mergeElements() }.isEmpty)
  }

  @Test func itemsAlikeKeepTheirOrderAndUnlikeOnesSwapSideBySide() async throws {
    let start = try drawnWithSpans(
      lists(integers(UInt32.self).atMost(9)), "1/1 5/9 1/1 3/9 1/1 3/9 0/1")
    let candidates = await ran(start) { await $0.sortItems() }
    #expect(candidates == [[1, 3, 1, 3, 1, 5, 0], [1, 3, 1, 5, 1, 3, 0]])
  }

  @Test func sortingStopsWhereACandidateLeftNoSuchParent() async throws {
    let start = try drawnWithSpans(
      lists(integers(UInt32.self).atMost(9)), "1/1 5/9 1/1 3/9 1/1 4/9 0/1")
    let candidates = await ran(start, failing: [[1, 3, 1, 5, 1, 4, 0]]) { await $0.sortItems() }
    #expect(candidates == [[1, 3, 1, 4, 1, 5, 0], [1, 3, 1, 5, 1, 4, 0]])
  }

  @Test func aChoiceLoweredToZeroOrByHalvingAgainIsProgress() async {
    #expect(await madeProgress(bare(under(9, [5])), failing: [[0]]) { await $0.lowerEach() })
    // Fails at 62 and 1000 alone: the search stops at 1000, halving again finds 62.
    let halved = await madeProgress(bare(under(1000, [1000])), failing: [[62]]) {
      await $0.lowerEach()
    }
    #expect(halved)
  }

  @Test func twoAlikeLoweredToZeroTogetherIsProgress() async {
    let start = bare(under(9, [3, 3]))
    #expect(await ran(start, failing: [[0, 0]]) { await $0.lowerTogether() } == [[0, 0]])
    #expect(await madeProgress(start, failing: [[0, 0]]) { await $0.lowerTogether() })
  }

  @Test func sortingStopsWhereACandidateLeftOnlyTheSpansBeforeTheParent() async throws {
    let start = try drawnWithSpans(
      lists(integers(UInt32.self).atMost(9)), "1/1 5/9 1/1 3/9 1/1 4/9 0/1")
    let onlyTheDraw = { (candidate: [Choice]) in spanned(.draw, candidate.count, candidate) }
    let candidates = await ran(start, failing: [[1, 3, 1, 5, 1, 4, 0]], drawn: onlyTheDraw) {
      await $0.sortItems()
    }
    #expect(candidates == [[1, 3, 1, 4, 1, 5, 0], [1, 3, 1, 5, 1, 4, 0]])
  }

  @Test func aPropertysDrawsSwapSideBySideWhereSortingThemAllPasses() async throws {
    let source = Source.spanned(under(9, [5, 3, 4]))
    for _ in 0..<3 { _ = source.draw(Digits(), in: .draw) }
    let candidates = await ran(source.typed) { await $0.sortItems() }
    #expect(candidates == [[3, 4, 5], [3, 5, 4]])
  }

  @Test func onlyARunOfTwoOrMoreFullChoicesLowersAsOneNumber() async {
    #expect(await ran(bare(under(.max, [3]) + under(9, [5]))) { await $0.lowerWideEach() }.isEmpty)
    // The digit before the run is no part of it: every candidate keeps it.
    let afterADigit = await ran(bare(under(9, [5]) + under(.max, [1, 2]))) {
      await $0.lowerWideEach()
    }
    #expect(afterADigit.first == [5, 0, 0] && afterADigit.allSatisfy { $0.first == 5 })
    #expect(await ran(bare(under(.max, [5]) + under(9, [7]))) { await $0.lowerWideEach() }.isEmpty)
    let two = under(.max, [0, 1]) + under(9, [7])
    #expect(await ran(bare(two)) { await $0.lowerWideEach() } == [[0, 0, 7]])
  }

  @Test func aWideValueThatFailsHalfwayIsKeptAndSearchedBelow() async {
    let halfway: [UInt64] = [0, 1 << 63]
    let candidates = await ran(bare(under(.max, [1, 0])), failing: [halfway]) {
      await $0.lowerWideEach()
    }
    #expect(candidates.prefix(3) == [[0, 0], halfway, [0, 1 << 62]])
  }

  /// Once 1 fails there's nothing odd below it, so the pass ends there.
  @Test func theLeastOddNumberIsTriedAloneAndEndsTheSearch() async {
    let candidates = await ran(bare(under(.max, [1, 3])), failing: [[0, 1]]) {
      await $0.lowerWideEach()
    }
    #expect(candidates.last == [0, 1])
  }

  /// Halfway from 0 to 2^64 + 2 is 2^63 + 1, an odd number; the even one beside it is 2^63, which
  /// fails, so the search goes down from there and not up.
  @Test func halvingAgainKeepsTheSign() async {
    let candidates = await ran(bare(under(.max, [1, 2])), failing: [[0, 1 << 63]]) {
      await $0.lowerWideEach()
    }
    #expect(candidates.contains([0, 1 << 63]) && candidates.contains([0, 1 << 62]))
    #expect(!candidates.contains([0, 3 << 62]))
  }

  /// From 2^64 + 2, halving never tries 7 or 8 less: the steps do, and stop there.
  @Test func theStepsEndAtEightBelow() async {
    let candidates = await ran(bare(under(.max, [1, 2]))) { await $0.lowerWideEach() }
    let (seven, eight) = (UInt64.max - 4, UInt64.max - 5)
    #expect(candidates.dropLast().last == [0, seven] && candidates.last == [0, eight])
  }

  @Test func limbsHalveAndStepAsNumbersDo() {
    #expect(midpoint([0, 0], [1, 0]) == [0, 1 << 63])
    #expect(midpoint([0, 3], [0, 8]) == [0, 5])
    #expect(midpoint([.max, .max], [.max, .max]) == [.max, .max])
    #expect(midpoint([1, 1], [0, .max]) == [1, 0])
    #expect(twice([0, 3], 0) == [0, 6])
    #expect(twice([1, 1 << 63], 1) == [3, 1])
    #expect(less([1, 0], 1) == [0, .max])
    #expect(less([0, 7], 8) == nil)
    #expect(less([2, 7], 7) == [2, 0])
    #expect(moreThanOneApart([0, 0], [0, 2]))
    #expect(!moreThanOneApart([0, 1], [0, 2]))
    #expect(!moreThanOneApart([0, 0], [0, 0]))
    #expect(moreThanOneApart([0, .max], [1, 1]))
  }
}
