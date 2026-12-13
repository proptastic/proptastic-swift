import Testing

@testable import Proptastic

/// What `domain` draws from the choices a shrink from `start` ends at, replayed without spans,
/// failing where `fails` says.
func drawnWithoutSpans<D: IntoDomain>(
  _ domain: D, _ start: String, _ fails: @escaping (D.Value) -> Bool
) async throws -> D.Value {
  let first = Source.replay(try Choices(parsing: start))
  _ = first.draw(domain)
  let shrunk = await shrink(bare(first.choices.choices)) { candidate in
    let source = Source.replay(Choices(candidate))
    return fails(source.draw(domain)) ? bare(source.choices.choices) : nil
  }
  return Source.replay(Choices(shrunk.choices.choices)).draw(domain)
}

/// Numbers as a path draws its names: the first with no flag, each after it after a flag, and a
/// flag of 0 to end. Each number is twelve digits, so no other pass deletes one with its flag.
func names(_ source: Source) -> [UInt64] {
  let number = { (0..<12).reduce(UInt64(0)) { number, _ in number * 10 + source.choice(9) } }
  var drawn = [source.draw(domain { _ in number() }, in: .element)]
  for _ in 1..<5 {
    let flag = source.mark
    guard source.flag(0.5) else { break }
    drawn.append(source.draw(domain { _ in number() }, in: .element, from: flag))
  }
  return drawn
}

/// 555555555555 then 777777777777 shrunk, within `budget`, keeping the second: how many runs it
/// took, and what it found.
func merged(_ budget: Int) async throws -> (runs: Int, found: [UInt64]) {
  let fives = Array(repeating: "5/9", count: 12).joined(separator: " ")
  let sevens = Array(repeating: "7/9", count: 12).joined(separator: " ")
  let start = Source.spanned(try Choices(parsing: "\(fives) 1/1 \(sevens) 0/1").choices)
  _ = names(start)
  let runs = Ran()
  let shrunk = await shrink(start.typed, budget: budget) { candidate in
    runs.candidates.append([])
    let source = Source.spanned(candidate)
    return names(source).contains(777_777_777_777) ? source.typed : nil
  }
  return (runs.candidates.count, names(Source.replay(Choices(shrunk.choices.choices))))
}

@Suite struct PassCornerTests {
  @Test func theElementAfterAFirstWithNoFlagTakesItsPlace() async throws {
    let (runs, found) = try await merged(shrinkBudget)
    #expect(found == [777_777_777_777])
    #expect(runs == 971)
  }

  @Test func theMergePassKeepsToItsBudget() async throws {
    #expect(try await merged(549).runs == 549)
  }

  @Test func anItemsFlagIsFoundPastChoicesThatCouldBeNothingElse() async throws {
    let items = domain { source in
      var out: [UInt64] = []
      while source.flag(0.5) {
        _ = source.choice(0)
        out.append(source.choice(1000))
      }
      return out
    }
    let start = "1 0 500 1 0 500 1 0 500 1 0 500 1 0 500 1 0 500 0"
    #expect(
      try await drawnWithoutSpans(items, start) { $0.reduce(0, +) >= 3000 } == [1000, 1000, 1000])
  }

  @Test func valuesOfABoundPastTheLargestSignedOneArentGathered() async throws {
    let quarter = UInt64(1) << 62
    let fails = { (items: [UInt64]) in
      (items.count == 3 && items.reduce(0, &+) >= (1 << 63) + 10)
        || (items.count == 2 && items[0] > quarter && items[1] == quarter)
    }
    let found = try await drawnWithoutSpans(
      lists(integers(UInt64.self)), "1 \(quarter) 1 \(quarter) 1 20 0", fails)
    #expect(found.count == 3)
  }

  @Test func aFillThatLeavesNothingEndsThePass() async {
    let shrunk = await shrink(bare(under(9, [0, 3, 3]))) { candidate in
      candidate.map(\.value) == [0, 0, 6] ? bare([]) : nil
    }
    #expect(shrunk.choices.choices.isEmpty)
  }
}
