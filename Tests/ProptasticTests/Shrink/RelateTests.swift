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
    return fails(pair.first, pair.second) ? source.typed : nil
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
    #expect((next.first, next.second) == (0, 1))
    let least = try await related(numbers, ints(37, 38)) { first, second in
      second == first &+ 1 && first >= 20
    }
    #expect((least.first, least.second) == (20, 21))
    #expect(least.runs <= 20)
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
    #expect((pair.first, pair.second) == (0, 1))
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
      return pair.first == pair.second || pair == (3, 40) ? source.typed : nil
    }
    let shrunk = await Proptastic.related(begin.typed, budget: 100, seeing: test)
    #expect(shrunk.choices.choices.map(\.value) == [3, 3])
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
      return pair.second == pair.first &+ 1 ? source.typed : nil
    }
    let shrunk = await shrunkRelated(begin.typed, seeing: test)
    #expect(shrunk.choices.choices.map(\.value) == [0, 1])
    #expect(shrunk.runs < shrinkBudget)
    let alone = await shrink(begin.typed, seeing: test)
    #expect(alone.choices.choices.map(\.value) != [0, 1])
  }
}
