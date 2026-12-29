import Testing

@testable import Proptastic

/// A `Whole` drawn as a domain, so a test can replay it.
private struct Keys: Domain {
  let whole: Whole
  func draw(_ source: Source) -> UInt128 { whole.draw(source) }
}

@Suite struct WholeTests {
  /// The keys of `-5...3`, as `Int8`'s would be: offset so that 0 is 100.
  let small = Whole(min: 95, max: 103, zero: 100)

  @Test func oneChoiceDrawsAsOneLimbDoes() {
    let wholes = [
      Whole(min: 0, max: 1000, zero: 0), Whole(min: 90, max: 1000, zero: 100),
      Whole(min: 0, max: 0, zero: 0), Whole(min: 0, max: 100, zero: 0),
      Whole(min: 5, max: UInt128(UInt64.max), zero: 9),
    ]
    for whole in wholes + wholes.map({ whole in whole.withWidths(true) }) {
      let bound = UInt64(whole.bound)
      let near = whole.nearEnd().map { index in
        Near(limbs: [UInt64(index)], chance: nearEndChance)
      }
      let widths = whole.widths().map { width in [UInt64(width)] }
      #expect(whole.hasWidths == !widths.isEmpty)
      var (one, limbs) = (SplitMix64(seed: 7), SplitMix64(seed: 7))
      for _ in 0..<400 {
        let drawn = atRandom(&limbs, [bound], near: near, widths: widths)
        #expect([oneAtRandom(&one, bound, whole)] == drawn)
      }
      // The unit drawn is each chance exactly, which is a miss: below it, never at it.
      one = SplitMix64(seed: 0xceb5_f01a_47e1_476d)
      limbs = one
      let drawn = atRandom(&limbs, [bound], near: near, widths: widths)
      #expect([oneAtRandom(&one, bound, whole)] == drawn)
    }
  }

  @Test func indicesGoOutFromZeroThePositiveFirstThenToTheFarEnd() {
    #expect((0...8).map(small.at) == [100, 101, 99, 102, 98, 103, 97, 96, 95])
  }

  @Test func aRangeWiderBelowThanAboveEndsBelow() {
    // -2...6: up 6, down 2.
    let whole = Whole(min: 98, max: 106, zero: 100)
    #expect((0...8).map(whole.at) == [100, 101, 99, 102, 98, 103, 104, 105, 106])
  }

  @Test func aRangeWithoutZeroStartsAtTheEndNearestIt() {
    #expect((0...3).map(Whole(min: 110, max: 113, zero: 100).at) == [110, 111, 112, 113])
    #expect((0...3).map(Whole(min: 80, max: 83, zero: 100).at) == [83, 82, 81, 80])
  }

  @Test func itsBoundIsTheSpanAndAReplayReadsTheIndex() throws {
    #expect(try replayed(Keys(whole: small), "5/8") == (103, "5/8"))
    #expect(try replayed(Keys(whole: small), "12/8") == (95, "8/8"))
  }

  @Test func theNearEndIsTheLastOfThePairs() {
    #expect(small.nearEnd() == 5)
    #expect(Whole(min: 98, max: 106, zero: 100).nearEnd() == 4)
    #expect(Whole(min: 110, max: 113, zero: 100).nearEnd() == nil)
    #expect(Whole(min: 80, max: 83, zero: 100).nearEnd() == nil)
    #expect(Whole(min: 100, max: 100, zero: 100).nearEnd() == nil)
  }

  @Test func eachKeysChoicesDrawItAndAKeyOutsideHasNone() {
    let wholes = [small, Whole(min: 98, max: 106, zero: 100), Whole(min: 110, max: 113, zero: 100)]
    for whole in wholes {
      for index in 0...whole.span {
        #expect(whole.choices(of: whole.at(index)) == [UInt64(index)])
      }
    }
    #expect(small.choices(of: 94) == nil)
    #expect(small.choices(of: 104) == nil)
    #expect(Whole(min: 98, max: 106, zero: 100).choices(of: 97) == nil)
    #expect(Whole(min: 98, max: 106, zero: 100).choices(of: 107) == nil)
    #expect(Whole(min: 110, max: 113, zero: 100).choices(of: 109) == nil)
    #expect(Whole(min: 80, max: 83, zero: 100).choices(of: 84) == nil)
    #expect(Whole(min: 80, max: 83, zero: 100).choices(of: .max) == nil)
    #expect(Whole(min: 80, max: 83, zero: 100).choices(of: 80) == [3])
  }

  @Test func aWideKeysChoicesAreTwoTheMostSignificantFirst() throws {
    let all = Whole(min: 0, max: .max, zero: 1 << 127)
    let key: UInt128 = (1 << 127) + (1 << 64)
    let choices = try #require(all.choices(of: key))
    #expect(choices == [1, .max])
    #expect(all.at(number(of: choices)) == key)
    #expect(all.choices(of: 0) == [.max, .max])
  }

  @Test func atRandomBothEndsComeUpOften() {
    let draws = sampled(
      Keys(whole: Whole(min: 0, max: 2_000_000, zero: 1_000_000)), seed: 17, count: 4000)
    // Each end about one try in 16, the far end a little less, as the near end comes first.
    #expect((150..<400).contains(draws.filter { key in key == 0 }.count))
    #expect((150..<400).contains(draws.filter { key in key == 2_000_000 }.count))
  }

  /// An index between two left out is drawn by its place among those kept.
  @Test func anIndexBetweenTwoLeftOutIsCountedPastTheFirst() throws {
    let gapped = try #require(small.without([101, 103]))
    #expect(gapped.choices(of: 102) == [2])
    #expect(gapped.choices(of: 98) == [3])
    #expect(gapped.choices(of: 103) == nil)
  }

  @Test func aRangeWithNoneLeftIsNone() {
    #expect(small.without(Array(95...103)) == nil)
    #expect(small.without(Array(96...103)) != nil)
    #expect(Whole(min: 100, max: 100, zero: 100).without([100]) == nil)
  }

  @Test func onlyAWholeNumberDomainLeansToItsWidths() {
    #expect(Whole(min: 0, max: 1000, zero: 0).widths() == [])
    #expect(Whole(min: 0, max: 1000, zero: 0).withWidths(true).widths() == [127, 128, 255, 256])
  }
}

@Suite struct WideTests {
  @Test func aNumbersLimbsAreOneOrTwoTheMostSignificantFirst() {
    #expect(limbs(of: 0) == [0])
    #expect(limbs(of: UInt128(UInt64.max)) == [.max])
    #expect(limbs(of: 1 << 64) == [1, 0])
    #expect(limbs(of: 5, count: 2) == [0, 5])
    #expect(limbs(of: 5, count: 1) == [5])
    #expect(limbs(of: (7 << 64) + 5, count: 2) == [7, 5])
  }

  @Test func aSmallBoundIsTheBoundWhereItsLess() {
    #expect(small(255, [0, 9]) == [0, 9])
    #expect(small(255, [1, 0]) == [0, 255])
    #expect(small(3, [3]) == [3])
  }

  @Test func uniformDrawsStayInTheBoundAndReachIt() throws {
    var random = SplitMix64(seed: 7)
    for bound: [UInt64] in [[0, 0, 2], [0, 1, .max], [1, 0, 0], [3, .max]] {
      // The leading limb that isn't 0 reaches its bound's, but for 1 alone above zeros.
      let lead = try #require(bound.firstIndex { limb in limb != 0 })
      var reached = false
      for _ in 0..<2000 {
        let drawn = upTo(&random, bound)
        #expect(drawn.count == bound.count)
        #expect(!bound.lexicographicallyPrecedes(drawn))
        #expect(drawn[..<lead] == bound[..<lead])
        reached = reached || drawn[lead] == bound[lead]
      }
      #expect(reached == (bound != [1, 0, 0]))
    }
  }

  @Test func aBoundOfZerosDrawsZeros() {
    var random = SplitMix64(seed: 1)
    #expect(upTo(&random, [0, 0]) == [0, 0])
  }

  @Test func aWideDrawLeansToSmallIndicesAndTheBound() {
    let bound: [UInt64] = [1 << 40, 0, 0]
    var random = SplitMix64(seed: 3)
    let near = Near(limbs: [0, 0, 9], chance: 1.0 / 16)
    let draws = (0..<3200).map { _ in atRandom(&random, bound, near: near, widths: []) }
    func count(_ wanted: ([UInt64]) -> Bool) -> Int { draws.filter(wanted).count }
    // The near end and the bound each about one try in 16; up to 3 or 255 each about 30%.
    #expect((120..<300).contains(count { drawn in drawn == [0, 0, 9] }))
    #expect((120..<300).contains(count { drawn in drawn == bound }))
    #expect((700..<1300).contains(count { drawn in drawn[..<2] == [0, 0] && drawn[2] <= 3 }))
    #expect((1600..<2400).contains(count { drawn in drawn[..<2] == [0, 0] && drawn[2] <= 255 }))
  }

  /// With no near end and no widths, a wide draw of one limb is a single choice, drawn as
  /// `choice` draws it: the law a single choice follows (decision 87).
  @Test func aOneLimbDrawWithNothingToLeanToIsAChoice() {
    for seed in UInt64(0)..<200 {
      let bound = seed * 37 % 1000
      let wide = Source.random(seed).wider([bound], near: nil, widths: [])
      #expect(wide == [Source.random(seed).choice(bound)])
    }
  }

  /// A replay out of choices draws a wide index's missing limbs as 0.
  @Test func aReplayOutOfChoicesDrawsNoughtForTheRest() throws {
    let replay = Source.replay(try Choices(parsing: "2"))
    #expect(replay.wider([5, 7, 9], near: nil, widths: []) == [2, 0, 0])
  }

  /// Below leading zeros, one limb left is drawn as a single uniform choice is.
  @Test func oneLimbBelowZerosIsDrawnAsAUniformChoice() {
    for seed in UInt64(0)..<50 {
      var wide = SplitMix64(seed: seed)
      var single = SplitMix64(seed: seed)
      #expect(upTo(&wide, [0, 1000]) == [0, single.upTo(1000)])
    }
  }

  /// The near end comes up only below its chance: a unit exactly at it draws something else.
  @Test func aUnitAtTheNearChanceIsNotTheNearEnd() {
    var unit = SplitMix64(seed: 9)
    var random = SplitMix64(seed: 9)
    let near = Near(limbs: [999], chance: unit.unit())
    #expect(atRandom(&random, [1000], near: near, widths: []) != [999])
    var below = SplitMix64(seed: 9)
    let more = Near(limbs: [999], chance: near.chance.nextUp)
    #expect(atRandom(&below, [1000], near: more, widths: []) == [999])
  }

  /// A width comes up only below its chance past the near end's: exactly at it, something else.
  @Test func aUnitAtTheWidthChanceIsNoWidth() throws {
    let seed = try #require(
      (UInt64(0)..<1000).first { seed in
        var random = SplitMix64(seed: seed)
        return (0.125..<0.25).contains(random.unit())
      })
    var unit = SplitMix64(seed: seed)
    let drawn = unit.unit()
    let near = Near(limbs: [999], chance: drawn - widthChance)
    try #require(drawn - near.chance == widthChance)
    var random = SplitMix64(seed: seed)
    #expect(atRandom(&random, [1000], near: near, widths: [[777]]) != [777])
    let closer = Near(limbs: [999], chance: near.chance.nextUp)
    var again = SplitMix64(seed: seed)
    #expect(atRandom(&again, [1000], near: closer, widths: [[777]]) == [777])
  }

  @Test func aWidthComesUpOneDrawIn16() {
    var random = SplitMix64(seed: 5)
    let draws = (0..<3200).map { _ in atRandom(&random, [1000], near: nil, widths: [[500]]) }
    #expect((120..<300).contains(draws.filter { drawn in drawn == [500] }.count))
  }
}
