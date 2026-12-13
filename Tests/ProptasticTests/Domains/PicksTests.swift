import Testing

@testable import Proptastic

@Suite struct ElementsTests {
  @Test func elementsPickByIndexTheFirstTheSimplest() throws {
    let sides = elements("buy", "sell", "hold")
    #expect(try replayed(sides, "") == ("buy", "0/2"))
    #expect(try replayed(sides, "2") == ("hold", "2/2"))
    let holds = sampled(sides, seed: 5, count: 3000).filter { side in side == "hold" }.count
    #expect((900..<1100).contains(holds))
  }

  @Test func aCollectionsElementsArePickedAsGiven() throws {
    #expect(try replayed(elements(["buy", "sell"]), "1") == ("sell", "1/1"))
    #expect(try replayed(elements(1...3), "2").value == 3)
  }

  @Test func elementsNeedAValue() {
    #expect(refusal(elements([Int]())) == "proptastic: elements(…) needs at least one value")
    #expect(refusal(elements(1, 2)) == nil)
  }

  /// Every copy of a value left out goes, so the rest are picked in order (decision 92).
  @Test func excludingLeavesEveryCopyOut() throws {
    let sides = elements("buy", "hold", "sell", "hold").excluding("hold")
    #expect(try replayed(sides, "1") == ("sell", "1/1"))
    #expect(
      refusal(elements("hold").excluding("hold"))
        == "proptastic: elements(…).excluding(…) leaves no value to draw")
    #expect(refusal(elements([String]()).excluding("x"))?.contains("needs at least one") == true)
  }
}

@Suite struct OneOfTests {
  @Test func oneOfPicksAPartThenDrawsFromIt() throws {
    let parts = oneOf(
      integers(UInt8.self).atMost(3), integers(UInt8.self).atLeast(10).atMost(12))
    #expect(try replayed(parts, "0 3") == (3, "0/1 3/3"))
    #expect(try replayed(parts, "1 2") == (12, "1/1 2/2"))
    #expect(try replayed(oneOf(elements(5)), "") == (5, "0/0 0/0"))
  }

  @Test func aWeightedPartTakesItsWeightsShareOfPicks() throws {
    let parts = oneOf(weighted(3, elements(0)), elements(1), weighted(2, elements(2)))
    let picked = try (0..<6).map { pick in try replayed(parts, "\(pick)").value }
    #expect(picked == [0, 0, 0, 1, 2, 2])
    #expect(try replayed(parts, "").choices == "0/5 0/0")
    let firsts = sampled(parts, seed: 6, count: 6000).filter { part in part == 0 }.count
    #expect((2800..<3200).contains(firsts))
  }

  @Test func aWeightMustBeAtLeastOne() throws {
    #expect(
      refusal(weighted(0, booleans()))
        == "proptastic: weighted(…) needs a weight of 1 or more, not 0")
    #expect(refusal(weighted(1, booleans())) == nil)
    #expect(try replayed(weighted(2, booleans()), "1").value)
  }

  /// A part with no values refuses the whole, the first such part saying why.
  @Test func aRefusedPartRefusesTheWhole() {
    let refused = integers().atLeast(2).atMost(1)
    #expect(refusal(oneOf(integers(), refused))?.contains("atLeast(2).atMost(1)") == true)
    #expect(refusal(oneOf(integers(), weighted(2, refused))) != nil)
    #expect(refusal(oneOf(integers(), integers())) == nil)
  }
}

@Suite struct CombinatorsTests {
  @Test func mapDrawsAsItsDomainDoes() throws {
    let doubled = integers(UInt32.self).atMost(9).map { number in number * 2 }
    #expect(try replayed(doubled, "4") == (8, "4/9"))
  }

  @Test func filterKeepsTheFirstValueItPasses() throws {
    let even = integers(UInt8.self).atMost(9).filter { number in number % 2 == 0 }
    #expect(try replayed(even, "3 5 4") == (4, "3/9 5/9 4/9"))
  }

  /// A filter that finds no value in 100 draws rejects the try, which the property discards.
  @Test func aFilterThatFindsNothingRejectsTheTry() {
    let source = Source.random(1)
    _ = source.draw(booleans().filter { _ in false })
    #expect(source.rejected == "a filter")
    #expect(source.choices.choices.count == 100)
    let kept = Source.random(1)
    _ = kept.draw(booleans().filter { _ in true })
    #expect(kept.rejected == nil)
  }

  @Test func flatMapDrawsFromTheDomainItsValuePicks() throws {
    let picked = integers(UInt8.self).atMost(3).flatMap { most in integers(UInt8.self).atMost(most)
    }
    #expect(try replayed(picked, "2 7") == (2, "2/3 2/2"))
  }

  @Test func yourOwnDomainDrawsInTheOrderWritten() throws {
    let pairs = domain { source in (source.draw(booleans()), source.draw(elements("a", "b"))) }
    let drawn = try replayed(pairs, "1 1")
    #expect(drawn.value == (true, "b"))
    #expect(drawn.choices == "1/1 1/1")
  }

  /// `domain(…, into:)` and its trailing closure draw each domain in order (S1).
  @Test func aCombinedDomainMakesItsValueFromEachDraw() throws {
    let ordered = domain(integers(), integers()) { first, second in
      (min(first, second), max(first, second))
    }
    #expect(try replayed(ordered, "1 4").value == (-2, 1))
    let labelled = domain(integers(UInt8.self), booleans(), into: Labelled.init)
    #expect(try replayed(labelled, "3 1").value == Labelled(count: 3, flag: true))
  }

  /// A combined domain says the first refusal among its parts; a map, filter or flat map says its
  /// domain's.
  @Test func aRefusedPartRefusesWhatsMadeOfIt() {
    let refused = integers().atLeast(2).atMost(1)
    #expect(refusal(domain(integers(), refused) { first, second in first + second }) != nil)
    #expect(refusal(domain(integers(), integers()) { first, second in first + second }) == nil)
    #expect(refusal(refused.map { number in number }) != nil)
    #expect(refusal(refused.filter { _ in true }) != nil)
    #expect(refusal(refused.flatMap { _ in booleans() }) != nil)
    #expect(refusal(domain { source in source.draw(integers()) }) == nil)
  }
}

/// A type made by `domain(…, into:)` in a test.
private struct Labelled: Equatable {
  let count: UInt8
  let flag: Bool
}
