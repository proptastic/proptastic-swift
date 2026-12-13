import Testing

@testable import Proptastic

@Suite struct ListsTests {
  @Test func aListIsAFlagBeforeEachElementThenAZero() throws {
    let text = "1/1 0/4294967295 1/1 0/4294967295 0/1"
    #expect(try replayed(lists(integers(Int32.self)), text) == ([0, 0], text))
    #expect(try replayed(lists(integers(Int32.self)), "") == ([], "0/1"))
  }

  @Test func aListsLeastElementsTakeNoFlagAndItsMostEndsIt() throws {
    let sized = lists(booleans()).ofSize(atLeast: 2, atMost: 3)
    #expect(try replayed(sized, "1 0") == ([true, false], "1/1 0/1 0/1"))
    #expect(try replayed(sized, "1 1 1 1 1 1 1") == ([true, true, true], "1/1 1/1 1/1 1/1"))
    #expect(try replayed(lists(booleans()).ofSize(2), "1 1 1") == ([true, true], "1/1 1/1"))
    #expect(try replayed(lists(booleans()).nonEmpty(), "") == ([false], "0/1 0/1"))
  }

  @Test func anUnsizedListIsAtMost100LongAndUsuallyShort() throws {
    let long = try replayed(
      lists(booleans()), Array(repeating: "1", count: 300).joined(separator: " "))
    #expect(long.value.count == 100)
    let drawn = sampled(lists(booleans()), seed: 5, count: 2000)
    let mean = Double(drawn.map(\.count).reduce(0, +)) / 2000
    #expect((6.0..<8.0).contains(mean))
  }
}

@Suite struct SetsTests {
  @Test func aSetDropsAValueDrawnAgain() throws {
    let digits = sets(integers(UInt8.self).atMost(9))
    #expect(try replayed(digits, "1 3 1 3 1 4 0") == ([3, 4], "1/1 3/9 1/1 3/9 1/1 4/9 0/1"))
  }

  @Test func aSetDrawsUntilItHasItsLeast() throws {
    let pairs = sets(integers(UInt8.self).atMost(9)).ofSize(atLeast: 2)
    #expect(try replayed(pairs, "5 5 6 0") == ([5, 6], "5/9 5/9 6/9 0/1"))
    let one = sets(integers(UInt8.self)).ofSize(atMost: 1).nonEmpty()
    #expect(try replayed(one, "7 1 8").value == [7])
  }

  @Test func aSetThatCantReachItsLeastDiscardsTheTry() {
    let source = Source.random(1)
    #expect(source.draw(sets(booleans()).ofSize(3)).count == 2)
    #expect(source.rejected == "sets(…)")
  }

  @Test func givingUpComesAfterTenDrawsForEachAndAHundredMore() {
    let source = Source.random(1)
    #expect(reaches(120, 2, "sets(…)", source))
    #expect(source.rejected == nil)
    #expect(!reaches(121, 2, "sets(…)", source))
    #expect(source.rejected == "sets(…)")
  }
}

@Suite struct MapsTests {
  @Test func aMapDrawsEachKeyThenItsValueAndKeepsAKeysFirst() throws {
    let ages = maps(integers(UInt8.self).atMost(9), booleans())
    let (map, text) = try replayed(ages, "1 2 1 1 2 0 1 3 0 0")
    #expect(map == [2: true, 3: false])
    #expect(text == "1/1 2/9 1/1 1/1 2/9 0/1 1/1 3/9 0/1 0/1")
  }

  @Test func aMapDrawsUntilItHasItsLeast() throws {
    #expect(try replayed(maps(booleans(), booleans()).ofSize(1), "1 1").value == [true: true])
    let source = Source.random(2)
    #expect(source.draw(maps(booleans(), booleans()).ofSize(3)).count == 2)
    #expect(source.rejected == "maps(…)")
    let two = maps(booleans(), integers(UInt8.self)).ofSize(2)
    let (map, text) = try replayed(two, "0 4 0 5 1 6 1 1")
    #expect(map == [false: 4, true: 6])
    #expect(text == "0/1 4/255 0/1 5/255 1/1 6/255")
  }
}

@Suite struct OptionalsTests {
  @Test func anOptionalIsNilFirstThenAValue() throws {
    #expect(try replayed(optionals(integers(UInt8.self)), "") == (nil, "0/1"))
    #expect(try replayed(optionals(integers(UInt8.self)), "1 9") == (9, "1/1 9/255"))
    let some = sampled(optionals(booleans()), seed: 8, count: 4000).filter { $0 != nil }.count
    #expect((2800..<3200).contains(some))
  }
}

@Suite struct SizesTests {
  @Test func theSizeWordsMeanWhatTheySay() {
    let lists = Proptastic.lists(booleans())
    #expect(range(lists.ofSize(atLeast: 1, atMost: 50)) == 1...50)
    #expect(range(lists.ofSize(atMost: 50)) == 0...50)
    #expect(range(lists.ofSize(7)) == 7...7)
    #expect(range(lists) == 0...100)
  }

  @Test func anUnsaidUpperBoundIs100OrTwiceTheLower() {
    let lists = Proptastic.lists(booleans())
    #expect(range(lists.ofSize(atLeast: 3)) == 3...100)
    #expect(range(lists.ofSize(atLeast: 50)) == 50...100)
    #expect(range(lists.ofSize(atLeast: 51)) == 51...102)
    #expect(range(lists.ofSize(atLeast: 500)) == 500...1000)
    #expect(range(lists.ofSize(atLeast: .max)) == Int.max...Int.max)
    #expect(range(lists.ofSize(atLeast: .max / 2)) == Int.max / 2...Int.max - 1)
    #expect(range(lists.ofSize(atLeast: .max / 2 + 1)) == Int.max / 2 + 1...Int.max)
  }

  @Test func aSizeWithNothingBetweenItsBoundsIsRefusedAsWritten() {
    #expect(
      refusal(lists(booleans()).ofSize(atLeast: 9, atMost: 3)) == """
        proptastic: ofSize(atLeast: 9, atMost: 3) has no sizes, because 9 is above 3.
        Swap the bounds, or drop one:
          ofSize(atLeast: 3, atMost: 9)
        """)
    #expect(
      refusal(sets(booleans()).ofSize(-1))
        == "proptastic: ofSize(-1) has no sizes, because a size is 0 or more.")
    #expect(refusal(maps(booleans(), booleans()).ofSize(atMost: -1))?.contains("0 or more") == true)
    #expect(refusal(lists(booleans()).ofSize(atLeast: -1))?.contains("0 or more") == true)
    let first = refusal(lists(booleans()).ofSize(atLeast: 9, atMost: 3).ofSize(-1))
    #expect(first?.contains("9 is above 3") == true)
    #expect(
      refusal(lists(booleans()).ofSize(-1).ofSize(atLeast: 9, atMost: 3))?.contains("0 or") == true)
  }

  @Test func nonEmptyRaisesBothEndsToOne() {
    #expect(range(lists(booleans()).ofSize(0).nonEmpty()) == 1...1)
    #expect(range(lists(booleans()).ofSize(atLeast: 3, atMost: 5).nonEmpty()) == 3...5)
    #expect(range(lists(booleans()).nonEmpty()) == 1...100)
  }

  @Test func anAverageSizeSetsEachCollectionsChanceOfOneMore() {
    #expect(lists(booleans()).sizing.more == moreChance)
    #expect(lists(booleans()).averageSize(3).sizing.more == 0.75)
    #expect(sets(integers(UInt8.self)).ofSize(atLeast: 2).averageSize(5).sizing.more == 0.75)
    #expect(maps(booleans(), booleans()).ofSize(atLeast: 4).averageSize(2).sizing.more == 0)
    #expect(lists(booleans()).nonEmpty().averageSize(1).sizing.more == 0)
    let kept = lists(booleans()).averageSize(9).ofSize(atMost: 50).nonEmpty()
    #expect(kept.sizing.average == 9)
  }

  @Test func anAverageSizeIsTheMeanWithinTheBounds() {
    let drawn = sampled(
      lists(booleans()).averageSize(20).ofSize(atMost: 1000), seed: 7, count: 2000)
    let mean = Double(drawn.map(\.count).reduce(0, +)) / 2000
    #expect((18.0..<22.0).contains(mean))
    #expect(
      sampled(lists(booleans()).averageSize(0), seed: 3, count: 50).allSatisfy { list in
        list.isEmpty
      })
  }

  @Test(arguments: [-1, Double.nan, .infinity])
  func anAverageSizeMustBeASize(average: Double) {
    #expect(
      refusal(lists(booleans()).averageSize(average))
        == "proptastic: averageSize() needs a size of 0 or more, not \(average).")
  }

  @Test func aRefusedSizeKeepsItsFirstReason() {
    let refused = lists(booleans()).averageSize(-1).averageSize(.nan)
    #expect(refusal(refused)?.hasSuffix("not -1.0.") == true)
    #expect(lists(booleans()).averageSize(0).sizing.more == 0)
  }

  /// A collection says its elements' refusal, or its keys' or values'.
  @Test func aCollectionSaysWhatItsPartsRefuse() {
    let refused = integers().atLeast(1).atMost(0)
    #expect(refusal(lists(refused)) != nil)
    #expect(refusal(sets(refused)) != nil)
    #expect(refusal(maps(refused, booleans())) != nil)
    #expect(refusal(maps(booleans(), refused)) != nil)
    #expect(refusal(optionals(refused)) != nil)
    #expect(refusal(maps(booleans(), booleans())) == nil)
  }

  private func range<D: SizedDomain>(_ domain: D) -> ClosedRange<Int> {
    domain.sizing.least...domain.sizing.most
  }
}
