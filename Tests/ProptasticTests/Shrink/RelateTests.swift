import Testing

@testable import Proptastic

/// What bringing the draws together reaches from the choices `start`, each two draws of `domain`
/// failing where `fails` says: the values it ends at, its runs and its steps.
private func related<D: IntoDomain>(
  _ domain: D, _ start: String, budget: Int = 100, _ fails: @escaping (D.Value, D.Value) -> Bool
) async throws -> Reached<D.Value> {
  let draw = { (source: Source) in (source.draw(domain, in: .draw), source.draw(domain, in: .draw))
  }
  let begin = Source.spanned(try Choices(parsing: start).choices)
  let first = draw(begin)
  #expect(fails(first.0, first.1), "\(start) fails")
  let test = ShrinkTest.failing { candidate in
    let source = Source.spanned(candidate)
    let pair = draw(source)
    return fails(pair.0, pair.1) ? source.typed : nil
  }
  let shrunk = await Proptastic.related(begin.typed, budget: budget, seeing: test)
  let end = draw(.replay(shrunk.choices.choices))
  return Reached(first: end.0, second: end.1, runs: shrunk.runs, steps: shrunk.steps)
}

/// Where bringing two draws together ended, and what it cost.
private struct Reached<Value> {
  let first: Value
  let second: Value
  let runs: Int
  let steps: Int
}

/// A byte, one choice.
private var bytes: Integers<UInt8> { integers(UInt8.self) }

/// The choices of two 32-bit numbers, as text: index 0 is 0, then 1, -1, 2, -2…
private func ints(_ first: Int32, _ second: Int32) -> String {
  let index = { (value: Int32) in value > 0 ? 2 * Int(value) - 1 : -2 * Int(value) }
  return "\(index(first))/4294967295 \(index(second))/4294967295"
}

/// Two draws drawn alike brought together once shrinking is stuck (decision 193).
@Suite struct RelateTests {
  /// The first two draws, under unlike bounds, go down a step a round whatever the turns do, and
  /// the third gives each turn something to try, so the runs count the turns. A round ends on 500
  /// runs exactly here, and has its turn; the next comes 500 runs after that one ends.
  @Test func eachTurnComes500RunsAfterTheLast() async throws {
    let lower = integers(Int32.self).atLeast(0).atMost(1000)
    let higher = integers(Int32.self).atLeast(0).atMost(1001)
    let draw = { (source: Source) in
      [lower, higher, lower].map { domain in source.draw(domain, in: .draw) }
    }
    let fails = { (three: [Int32]) in abs(three[0] - three[1]) == 1 && three[2] >= 16 }
    let begin = Source.spanned(try Choices(parsing: "130/1000 131/1001 64/1000").choices)
    #expect(fails(draw(begin)))
    let test = ShrinkTest.failing { candidate in
      let source = Source.spanned(candidate)
      return fails(draw(source)) ? source.typed : nil
    }
    for (budget, end, steps) in [(511, [120, 119, 16], 23), (2000, [86, 87, 16], 90)] {
      let shrunk = await shrunkRelated(begin.typed, budget: budget, seeing: test)
      #expect(draw(.replay(shrunk.choices.choices)) == end.map(Int32.init))
      #expect((shrunk.runs, shrunk.steps) == (budget, steps))
    }
  }

  @Test func theHigherDrawIsSetEqualToTheLower() async throws {
    let later = try await related(bytes, "3/255 40/255") { first, second in
      first == second || (first, second) == (3, 40)
    }
    #expect((later.first, later.second, later.runs, later.steps) == (3, 3, 1, 1))
    let earlier = try await related(bytes, "40/255 3/255") { first, second in
      first == second || (first, second) == (40, 3)
    }
    #expect((earlier.first, earlier.second, earlier.runs, earlier.steps) == (3, 3, 1, 1))
  }

  /// From [1] and [2], lists all 0 are empty, so the element alone is zeroed: [0] and [1].
  @Test func aListsElementIsSetToItsSimplest() async throws {
    let start = "1/1 1/4294967295 0/1 1/1 3/4294967295 0/1"
    let end = try await related(lists(integers(Int32.self)), start) { xs, ys in
      xs.count == 1 && ys.count == 1 && ys[0] == xs[0] &+ 1
    }
    #expect((end.first, end.second) == ([0], [1]))
    #expect((end.runs, end.steps) == (8, 1))
  }

  /// From [4, 4] and [4, 5], all four numbers must drop at once: a draw's are, to [0, 0].
  @Test func aDrawsChoicesAreAllSetToTheirSimplest() async throws {
    let two = lists(bytes).ofSize(2)
    let end = try await related(two, "4/255 4/255 4/255 5/255") { first, second in
      first[0] == first[1] && second[0] == first[1] && second[1] == first[1] &+ 1
    }
    #expect((end.first, end.second) == ([0, 0], [0, 1]))
    #expect((end.runs, end.steps) == (7, 1))
  }

  @Test func theHigherIsSetOneOrTwoAboveTheLower() async throws {
    let one = try await related(bytes, "3/255 40/255") { first, second in
      second == first &+ 1 || (first, second) == (3, 40)
    }
    #expect((one.first, one.second) == (0, 1))
    let two = try await related(bytes, "3/255 40/255") { first, second in
      second == first &+ 2 || (first, second) == (3, 40)
    }
    #expect((two.first, two.second) == (0, 2))
  }

  @Test func aDrawIsNeverRaisedPastWhereItWas() async throws {
    // 4 and 5: equal passes, and 6, two above, would be larger than 5.
    let kept = try await related(bytes, "4/255 5/255") { first, second in
      second > first && second - first <= 2 && first >= 4
    }
    #expect((kept.first, kept.second, kept.runs, kept.steps) == (4, 5, 6, 0))
  }

  @Test func drawsAChoiceApartAreLoweredTogether() async throws {
    // A choice up is a number's other sign, so b = a + 1 is two choices up, and lowering both by
    // twos keeps it.
    let numbers = integers(Int32.self)
    let next = try await related(numbers, ints(37, 38)) { first, second in second == first &+ 1 }
    #expect((next.first, next.second, next.runs, next.steps) == (0, 1, 8, 2))
    let least = try await related(numbers, ints(37, 38)) { first, second in
      second == first &+ 1 && first >= 20
    }
    #expect((least.first, least.second, least.runs, least.steps) == (20, 21, 20, 4))
  }

  @Test func drawsAreLoweredByOnesWhereTwosPass() async throws {
    let odd = try await related(bytes, "5/255 6/255") { first, second in
      second == first &+ 1 && first % 2 == 1
    }
    #expect((odd.first, odd.second) == (1, 2))
  }

  @Test func theLowerIsSetToItsSimplestWhereLoweringBothCantReachIt() async throws {
    let pair = try await related(bytes, "1/255 3/255") { first, second in
      (first, second) == (1, 3) || (first, second) == (0, 1)
    }
    #expect((pair.first, pair.second, pair.runs, pair.steps) == (0, 1, 5, 1))
  }

  @Test func onlyDrawsDrawnAlikeAreRelated() async throws {
    let same = try await related(bytes, "3/255 3/255") { _, _ in true }
    #expect((same.first, same.second, same.runs, same.steps) == (3, 3, 0, 0))
    let mixed = Source.spanned(try Choices(parsing: "3/255 40/65535").choices)
    _ = (mixed.draw(bytes, in: .draw), mixed.draw(integers(UInt16.self), in: .draw))
    let test = ShrinkTest.failing { _ in mixed.typed }
    let shrunk = await Proptastic.related(mixed.typed, budget: 100, seeing: test)
    #expect((shrunk.runs, shrunk.steps) == (0, 0))
    let one = Source.spanned(try Choices(parsing: "3/255").choices)
    _ = one.draw(bytes, in: .draw)
    #expect(await Proptastic.related(one.typed, budget: 100, seeing: test).runs == 0)
  }

  @Test func theFieldsOfOneDrawsRecordAreItsDraws() async throws {
    let pairs = domain(bytes, bytes) { first, second in (first, second) }
    let begin = Source.spanned(try Choices(parsing: "3/255 40/255").choices)
    _ = begin.draw(pairs, in: .draw)
    let test = ShrinkTest.failing { candidate in
      let source = Source.spanned(candidate)
      let pair = source.draw(pairs, in: .draw)
      return pair.0 == pair.1 || pair == (3, 40) ? source.typed : nil
    }
    let shrunk = await Proptastic.related(begin.typed, budget: 100, seeing: test)
    #expect(shrunk.choices.choices.map(\.value) == [3, 3])
  }

  @Test func twoDrawsOfRecordsAreRelatedWhole() async throws {
    let pairs = domain(bytes, bytes) { first, second in [first, second] }
    let records = try await related(pairs, "3/255 40/255 3/255 41/255") { first, second in
      first == second || (first, second) == ([3, 40], [3, 41])
    }
    #expect((records.first, records.second) == ([3, 40], [3, 40]))
  }

  /// Draws of several choices are raised and lowered at the last choice where they differ, so
  /// two that differ in their first choice relate by it, not by their last.
  @Test func drawsOfSeveralChoicesRelateWhereTheyDiffer() async throws {
    let pairs = domain(bytes, bytes) { first, second in [first, second] }
    let records = try await related(pairs, "3/255 40/255 9/255 40/255") { first, second in
      (second[0] == first[0] &+ 1 && second[1] == first[1])
        || (first, second) == ([3, 40], [9, 40])
    }
    #expect((records.first, records.second) == ([0, 0], [1, 0]))
  }

  /// Lowered together at the choice where they differ, in each draw's own place: the second
  /// draw's choices start after the first's, and its first choice can't be lowered.
  @Test func drawsOfSeveralChoicesAreLoweredTogetherWhereTheyDiffer() async throws {
    let pairs = domain(bytes, bytes) { first, second in [first, second] }
    let records = try await related(pairs, "5/255 40/255 5/255 41/255") { first, second in
      first[0] == 5 && second[0] == 5 && second[1] == first[1] &+ 1
    }
    #expect((records.first, records.second) == ([5, 0], [5, 1]))
  }

  @Test func theLastDifferingChoiceIsWhereDrawsAreRelated() {
    let choices = { (values: [UInt64]) in values.map { Choice(value: $0, bound: 255) } }
    #expect(differing(choices([3, 40]), choices([9, 40])) == 0)
    #expect(differing(choices([3, 40]), choices([3, 41])) == 1)
    #expect(differing(choices([1, 2, 3]), choices([1, 2, 3])) == 2)
    #expect(differing([], []) == 0)
    #expect(raised(choices([3, 40]), by: 1, at: 0)?.map(\.value) == [4, 40])
    #expect(raised(choices([3, 40]), by: 1, at: 2) == nil)
  }

  /// The byte can be 0 only once the first number is: shrinking is stuck until the two numbers are
  /// brought together, then takes the byte down. A byte isn't drawn as a number is, so it's never
  /// brought together with them.
  @Test func shrinkingAgainCountsItsStepsAndRuns() async throws {
    let numbers = integers(Int32.self)
    let three = { (source: Source) in
      (
        source.draw(numbers, in: .draw), source.draw(numbers, in: .draw),
        source.draw(bytes, in: .draw)
      )
    }
    let begin = Source.spanned(try Choices(parsing: ints(37, 38) + " 9/255").choices)
    _ = three(begin)
    let test = ShrinkTest.failing { candidate in
      let source = Source.spanned(candidate)
      let (first, second, third) = three(source)
      let fails = second == first &+ 1 && (third == 9 || first == 0)
      return fails ? source.typed : nil
    }
    let shrunk = await shrunkRelated(begin.typed, seeing: test)
    #expect(shrunk.choices.choices.map(\.value) == [0, 1, 0])
    #expect((shrunk.runs, shrunk.steps) == (197, 4))
  }

  /// 1 and 0, brought together at the end, are what changing two places at once has two moves for:
  /// tried once shrinking is stuck there, not straight after the step that reached them.
  @Test func twoPlacesChangeOnlyOnceBringingTogetherIsStuck() async throws {
    let numbers = integers(Int32.self)
    let begin = Source.spanned(try Choices(parsing: ints(Int32.max, Int32.max - 1)).choices)
    let fails = { (source: Source) in
      let (first, second) = (source.draw(numbers, in: .draw), source.draw(numbers, in: .draw))
      return first > 0 && second == first - 1
    }
    #expect(fails(begin))
    let test = ShrinkTest.failing { candidate in
      let source = Source.spanned(candidate)
      return fails(source) ? source.typed : nil
    }
    let shrunk = await shrunkRelated(begin.typed, seeing: test)
    #expect(shrunk.choices.choices.map(\.value) == [1, 0])
    #expect((shrunk.runs, shrunk.steps) == (11, 2))
  }

  @Test func aLastChoiceAtItsBoundIsNotRaised() {
    #expect(raised([Choice(value: 255, bound: 255)], by: 0)?.first?.value == 255)
    #expect(raised([Choice(value: 254, bound: 255)], by: 1)?.first?.value == 255)
    #expect(raised([Choice(value: 255, bound: 255)], by: 1) == nil)
    #expect(raised([Choice(value: .max, bound: .max)], by: 1) == nil)
    #expect(raised([], by: 1) == nil)
  }

  @Test func relatingStopsWhenItsBudgetIsSpent() async throws {
    let spent = try await related(bytes, "100/255 101/255", budget: 1) { first, second in
      second == first &+ 1
    }
    #expect(spent.runs == 1)
    #expect((spent.first, spent.second) != (0, 1))
  }

  @Test func shrinkingGoesOnFromDrawsBroughtTogether() async throws {
    let numbers = integers(Int32.self)
    let begin = Source.spanned(try Choices(parsing: ints(Int32.max, Int32.min)).choices)
    _ = (begin.draw(numbers, in: .draw), begin.draw(numbers, in: .draw))
    let test = ShrinkTest.failing { candidate in
      let source = Source.spanned(candidate)
      let pair = (source.draw(numbers, in: .draw), source.draw(numbers, in: .draw))
      return pair.1 == pair.0 &+ 1 ? source.typed : nil
    }
    let shrunk = await shrunkRelated(begin.typed, seeing: test)
    #expect(shrunk.choices.choices.map(\.value) == [0, 1])
    #expect((shrunk.runs, shrunk.steps) == (24, 2))
    // Ranking the two takes a step at once; bringing them together, once shrinking is stuck, takes
    // one at 15, and shrinking again, bringing together again and changing both at once end at 24.
    // Within a budget, each phase has what the ones before it left.
    let start = begin.typed.choices.map(\.value)
    let phases = [
      (0, 0, start), (1, 1, [1, 3]), (14, 1, [1, 3]), (15, 2, [0, 1]), (21, 2, [0, 1]),
    ]
    for (budget, steps, values) in phases {
      let spent = await shrunkRelated(begin.typed, budget: budget, seeing: test)
      let reached = spent.choices.choices.map(\.value)
      #expect((spent.runs, spent.steps, reached) == (budget, steps, values))
    }
    let alone = await shrink(begin.typed, seeing: test)
    #expect(alone.choices.choices.map(\.value) != [0, 1])
  }
}
