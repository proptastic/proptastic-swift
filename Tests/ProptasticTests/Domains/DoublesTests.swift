import Testing

@testable import Proptastic

/// Any 64-bit choice's bound.
private let any = "18446744073709551615"

/// The fraction's bound.
private let unit = "\(fractionUnit)"

@Suite struct DoublesTests {
  @Test func zeroIsAWholeNumbersFirstChoices() throws {
    let (value, text) = try replayed(doubles(), "")
    #expect(value.bitPattern == (0.0 as Double).bitPattern)
    #expect(text == "0/2 0/\(any) 0/1 0/1")
    #expect(try replayed(doubles(), "0 2").value == -1)
  }

  @Test func theSecondKindAddsSixteenthsAwayFromZero() throws {
    #expect(try replayed(doubles(), "1 1 3") == (1.1875, "1/2 1/\(any) 3/15 0/1 0/1"))
    #expect(try replayed(doubles(), "1 2 3").value == -1.1875)
    #expect(try replayed(doubles(), "1 0 3").value == 0.1875)
  }

  @Test func theThirdKindIsAnythingInRangeByItsFraction() throws {
    #expect(try replayed(doubles(), "2 0") == (-.greatestFiniteMagnitude, "2/2 0/\(unit) 0/1 0/1"))
    #expect(try replayed(doubles(), "2 \(unit)").value == .greatestFiniteMagnitude)
    let half = fractionUnit / 2
    #expect(try replayed(doubles().atLeast(1).atMost(3), "2 \(half)").value == 2)
  }

  /// Decisions 145 and 157: the finite edges, in the contract's order, each a type's own.
  @Test func theFiniteEdgesAreTheContractsInOrder() throws {
    let drawn = try (0..<23).map { index in try replayed(doubles(), "0 0 0 1 \(index)").value }
    #expect(
      drawn == [
        0.1, -0.1, 0.2, -0.2, 0.3, -0.3, 1.15, -1.15, 0.29, -0.29, 4.35, -4.35, 0.5, -0.5, 1.5, 2.5,
        -2.5, 0.499_999_999_999_999_94, 9_007_199_254_740_992.0, 9_007_199_254_740_994.0,
        2.225_073_858_507_201_4e-308, 1.0e7, 0.001,
      ])
    #expect(try replayed(doubles(), "0 0 0 1 0").choices == "0/2 0/\(any) 0/1 1/1 0/22")
    #expect((0.499_999_999_999_999_94 as Double).nextUp == 0.5)
  }

  /// A float's edges are a float's own: each the nearest float, as its literal is.
  @Test func aFloatsEdgesAreItsOwn() throws {
    let floatEdges: [Float] = finiteEdges()
    let literals: [Float] = [
      0.1, -0.1, 0.2, -0.2, 0.3, -0.3, 1.15, -1.15, 0.29, -0.29, 4.35, -4.35, 0.5, -0.5, 1.5, 2.5,
      -2.5, 0.499_999_97, 16_777_216, 16_777_218, .leastNormalMagnitude, 1.0e7, 0.001,
    ]
    #expect(floatEdges == literals)
    #expect(try replayed(floats(), "0 0 0 1 17").value.nextUp == 0.5)
  }

  /// A range keeps the edges inside it, in order; a range with none draws no flag for them.
  @Test func aRangeKeepsTheEdgesInsideItAndOneWithNoneDrawsNoFlag() throws {
    let cents = doubles().atLeast(0).atMost(1)
    let kept = try (0..<8).map { index in try replayed(cents, "0 0 1 \(index)").value }
    #expect(
      kept == [0.1, 0.2, 0.3, 0.29, 0.5, 0.499_999_999_999_999_94, .leastNormalMagnitude, 0.001])
    #expect(try replayed(cents, "0 0 1 9").choices == "0/2 0/1 1/1 7/7")
    let toHalf = doubles().atLeast(0.25).atMost(0.5)
    #expect(try replayed(toHalf, "0 1 2").value == 0.5)
    #expect(try replayed(toHalf, "0 1 9").choices == "0/\(unit) 1/1 3/3")
    #expect(try replayed(doubles().atLeast(1_000).atMost(2_000), "0 0 1").choices == "0/2 0/1000")
    #expect(try replayed(floats().atLeast(1.0e8), "0 0 1").choices == "0/2 0/9223372036754775807")
  }

  /// An edge stands in for the number drawn before it, so lowering its flag gives that number back.
  @Test func anEdgeStandsInForTheNumberBeforeIt() throws {
    #expect(try replayed(doubles(), "0 4 0 1 3").value == -0.2)
    #expect(try replayed(doubles(), "0 4 0 0 3").value == -2)
    // The specials' flag comes first: set, it draws a special and no edge.
    #expect(try replayed(doubles(), "0 4 1 0 1 3").value.isNaN)
  }

  /// At random, the finite edges come up one try in 16 where any is in range, each as likely: the
  /// twelve amounts of money, which no plain path draws, about 12 in 368.
  @Test func atRandomAnEdgeComesUpAboutOneTryIn16() {
    let drawn = sampled(doubles().finite(), seed: 0x5eed, count: 16_000)
    let money: [Double] = Array(finiteEdges().prefix(12))
    #expect((450..<600).contains(drawn.filter(money.contains).count))
  }

  @Test func unboundedAFlagAfterTheNumberDrawsASpecial() throws {
    func special(_ index: Int) throws -> (value: Double, choices: String) {
      try replayed(doubles(), "0 0 1 \(index)")
    }
    #expect(try special(0).value.isNaN)
    #expect(try special(0).choices == "0/2 0/\(any) 1/1 0/4")
    #expect(try special(1).value == .infinity)
    #expect(try special(2).value == -.infinity)
    #expect(try special(3).value.bitPattern == (-0.0 as Double).bitPattern)
    #expect(try special(4).value == .leastNonzeroMagnitude)
    #expect(try replayed(floats(), "0 0 1 4").value == .leastNonzeroMagnitude)
  }

  /// Finite or bounded, the flag after the number is the finite edges', not the specials'.
  @Test func finiteAndBoundedNumbersDrawNoSpecial() throws {
    #expect(try replayed(doubles().finite(), "0 5 1") == (0.1, "0/2 5/\(any) 1/1 0/22"))
    #expect(
      try replayed(doubles().atLeast(-10), "0 5 1 22")
        == (0.001, "0/2 5/9223372036854775817 1/1 22/22"))
  }

  @Test func aRangeOfOneWholeNumberDrawsItWithSixteenths() throws {
    let aroundOne = doubles().atLeast(0.5).atMost(1.5)
    #expect(try replayed(aroundOne, "0 0 8") == (1.5, "0/1 0/0 8/15 0/1"))
    #expect(try replayed(aroundOne, "0 0 2").value == 1.125)
    #expect(try replayed(aroundOne, "1 0").value == 0.5)
    // Past the range, it draws by its fraction instead.
    let half = fractionUnit / 2
    #expect(try replayed(aroundOne, "0 0 12 \(half)") == (1, "0/1 0/0 12/15 \(half)/\(unit) 0/1"))
  }

  @Test func aRangeWithNoWholeNumberDrawsByItsFractionAlone() throws {
    #expect(try replayed(doubles().atLeast(0.25).atMost(0.75), "0") == (0.25, "0/\(unit) 0/1"))
  }

  @Test func aWholeNumberPastTheRangeDrawsByItsFraction() throws {
    #expect(try replayed(doubles().atLeast(-0.5).atMost(2.5), "1 3 15 \(unit)").value == 2.5)
  }

  @Test func floatsAreDrawnByTheSameLawsInTheirOwnRange() throws {
    #expect(try replayed(floats(), "1 1 3") == (1.1875, "1/2 1/\(any) 3/15 0/1 0/1"))
    #expect(try replayed(floats(), "2 \(unit)").value == .greatestFiniteMagnitude)
  }

  @Test func exclusiveBoundsAreTheNextNumberIn() throws {
    let above = doubles().greaterThan(0)
    #expect(try replayed(above, "2 0").value == .leastNonzeroMagnitude)
    #expect(try replayed(above, "0").value == 1)
    #expect(
      try replayed(doubles().lessThan(0).atLeast(-1), "2 \(unit)").value == -.leastNonzeroMagnitude)
    let nearOne = doubles().greaterThan(-1).lessThan(1)
    #expect(try replayed(nearOne, "2 \(unit)").value == 1 - Double.ulpOfOne / 2)
    #expect(try replayed(nearOne, "2 0").value == -1 + Double.ulpOfOne / 2)
    #expect(try replayed(floats().greaterThan(1).atMost(2), "2 0").value == 1 + Float.ulpOfOne)
    #expect(try replayed(floats().greaterThan(-2).atMost(-1.5), "2 0").value == -2 + Float.ulpOfOne)
  }

  @Test func anEmptyRangeIsRefusedInThePersonsWords() {
    #expect(
      refusal(doubles().atLeast(2).atMost(1)) == """
        proptastic: doubles().atLeast(2.0).atMost(1.0) has no values, because 2.0 is above 1.0.
        Swap the bounds, or drop one:
          doubles().atLeast(1.0).atMost(2.0)
        """)
    #expect(
      refusal(floats().finite().atLeast(.nan))?.hasPrefix(
        "proptastic: floats().finite().atLeast(nan) has no values, because nan is above "
          + "3.4028235e+38.") == true)
    #expect(
      refusal(doubles().atMost(.nan))?.contains("because -1.7976931348623157e+308 is above nan")
        == true)
    #expect(refusal(doubles().greaterThan(1).lessThan(1))?.contains("has no values") == true)
    #expect(refusal(doubles().atLeast(2).atMost(1).finite().atLeast(0))?.contains("2.0 is") == true)
    #expect(refusal(doubles().atLeast(1).atMost(1)) == nil)
  }

  @Test func atRandomSpecialsComeUpAboutOneTryIn16() {
    let drawn = sampled(doubles(), seed: 21, count: 4000)
    let specials = drawn.filter { value in
      value.isNaN || value.isInfinite || value == .leastNonzeroMagnitude
    }
    #expect((150..<350).contains(specials.count))
    #expect(
      sampled(doubles().finite(), seed: 21, count: 2000).allSatisfy { value in value.isFinite })
    let units = sampled(floats().atLeast(0).lessThan(1), seed: 22, count: 2000)
    #expect(units.allSatisfy { value in (0..<1).contains(value) })
    // The fraction's ends come up often, one try in 8 that draws by the fraction.
    #expect(units.filter { value in value == 0 }.count > 100)
  }

  @Test func aRangeOfOneNumberDrawsIt() throws {
    #expect(try replayed(doubles().atLeast(1.5).atMost(1.5), unit).value == 1.5)
  }

  @Test func atRandomAFractionIsMostlyBetweenItsEnds() {
    let inside = sampled(doubles().atLeast(0.25).atMost(0.75), seed: 23, count: 2000)
    #expect(inside.filter { value in value > 0.25 && value < 0.75 }.count > 1500)
  }

  @Test func aWholeNumberPastSixtyFourBitsIsHeldToTheirEnds() {
    #expect(saturated(1e19) == .max)
    #expect(saturated(-1e19) == .min)
    #expect(saturated(Double(Int64.min)) == .min)
    #expect(saturated(Double(Int64.max)) == .max)
    #expect(saturated(-5) == -5)
  }
}

@Suite struct EvenOrTests {
  @Test func aReplayReadsTheChoiceAndAtRandomTheLikelyComeUpWithTheirChance() throws {
    let source = Source.replay(try Choices(parsing: "7"))
    #expect(source.evenOr(9, likely: [0, 9], chance: 1) == 7)
    let random = Source.random(3)
    let drawn = (0..<1600).map { _ in random.evenOr(1000, likely: [0, 1000], chance: 1.0 / 8) }
    let ends = drawn.filter { value in value == 0 || value == 1000 }.count
    #expect((140..<270).contains(ends))
    #expect(Set(drawn).count > 600)
  }

  /// A likely value comes up only below its chance: a unit exactly at it draws evenly.
  @Test func aUnitAtTheChanceDrawsEvenly() {
    var unit = SplitMix64(seed: 11)
    let chance = unit.unit()
    let likely: [UInt64] = [999_999]
    #expect(Source.random(11).evenOr(1_000_000, likely: likely, chance: chance) != 999_999)
    #expect(Source.random(11).evenOr(1_000_000, likely: likely, chance: chance.nextUp) == 999_999)
  }
}
