import Testing

@testable import Proptastic

@Suite struct IntegersTests {
  @Test func integersDrawMinusOneAndTheLeastAsTheContractSays() throws {
    let pair = Pair(integers(Int32.self), integers(Int32.self))
    let text = "2/4294967295 4294967295/4294967295"
    let drawn = try replayed(pair, text)
    #expect(drawn.value.first == -1 && drawn.value.second == .min)
    #expect(drawn.choices == text)
  }

  @Test func choiceZeroIsZeroThenOutThePositiveFirst() throws {
    let drawn = try (0..<5).map { index in
      try replayed(integers(Int32.self), "\(index)/4294967295").value
    }
    #expect(drawn == [0, 1, -1, 2, -2])
    #expect(try replayed(integers(Int32.self), "4294967293").value == .max)
    #expect(try replayed(integers(Int32.self), "4294967294").value == -.max)
  }

  @Test func integersWithoutATypeAreInts() throws {
    let drawn = try replayed(integers(), "4")
    #expect(drawn.value == -2)
    #expect(drawn.choices == "4/18446744073709551615")
  }

  @Test func everyWidthDrawsItsEndsFromItsLastChoices() throws {
    #expect(try replayed(integers(Int8.self), "253/255") == (127, "253/255"))
    #expect(try replayed(integers(Int8.self), "255/255").value == -128)
    #expect(try replayed(integers(Int16.self), "65535/65535").value == .min)
    #expect(try replayed(integers(Int64.self), "18446744073709551613").value == .max)
    #expect(try replayed(integers(Int64.self), "18446744073709551615").value == .min)
    #expect(try replayed(integers(Int.self), "4").value == -2)
    #expect(try replayed(integers(UInt8.self), "255/255") == (255, "255/255"))
    #expect(try replayed(integers(UInt16.self), "7/65535").value == 7)
    #expect(try replayed(integers(UInt32.self), "4294967295/4294967295").value == .max)
    #expect(try replayed(integers(UInt64.self), "18446744073709551615").value == .max)
    #expect(try replayed(integers(UInt.self), "9").value == 9)
  }

  @Test func aPlatformWidthIsDrawnThrough64Bits() throws {
    #expect(try replayed(integers(Int.self), "0").choices == "0/18446744073709551615")
    #expect(try replayed(integers(UInt.self), "0").choices == "0/18446744073709551615")
  }

  @Test func a128BitIntegerTakesTwoChoicesTheMostSignificantFirst() throws {
    let max = UInt64.max
    #expect(try replayed(integers(Int128.self), "0 2") == (-1, "0/\(max) 2/\(max)"))
    #expect(try replayed(integers(Int128.self), "\(max) \(max)").value == .min)
    #expect(try replayed(integers(UInt128.self), "1 0").value == 1 << 64)
    #expect(try replayed(integers(UInt128.self), "0 0").value == 0)
    #expect(try replayed(integers(UInt128.self), "0").choices == "0/\(max) 0/\(max)")
  }

  @Test func aNarrow128BitRangeTakesOneChoice() throws {
    let small = integers(Int128.self).atLeast(-3).atMost(3)
    #expect(try replayed(small, "6") == (-3, "6/6"))
  }

  @Test func boundsNarrowTheRangeEachWordReplacingItsSide() throws {
    let digits = integers(Int32.self).atLeast(0).atMost(9)
    #expect(try replayed(digits, "9") == (9, "9/9"))
    #expect(try replayed(digits.atLeast(5), "0").value == 5)
    let exclusive = integers(Int32.self).greaterThan(0).lessThan(10)
    #expect(try replayed(exclusive, "0") == (1, "0/8"))
    #expect(try replayed(exclusive, "8").value == 9)
    #expect(try replayed(integers(Int64.self).atMost(-10), "0").value == -10)
  }

  @Test func boundsAtTheTypesEndsLeaveOneValue() throws {
    #expect(try replayed(integers(UInt8.self).greaterThan(254), "0").value == 255)
    #expect(try replayed(integers(Int8.self).lessThan(-127), "0").value == -128)
  }

  @Test func anEmptyRangeIsRefusedInThePersonsWords() {
    #expect(
      refusal(integers(Int32.self).atLeast(10).atMost(1)) == """
        proptastic: integers(Int32.self).atLeast(10).atMost(1) has no values, because 10 is above \
        1.
        Swap the bounds, or drop one:
          integers(Int32.self).atLeast(1).atMost(10)
        """)
    #expect(
      refusal(integers(UInt8.self).greaterThan(5).lessThan(6))?.hasPrefix(
        "proptastic: integers(UInt8.self).greaterThan(5).lessThan(6) has no values, because 6 is "
          + "above 5.") == true)
    #expect(
      refusal(integers().atLeast(0).atMost(-1))?.hasSuffix("\n  integers().atLeast(-1).atMost(0)")
        == true)
  }

  @Test func aBoundPastTheTypesEndIsRefused() {
    #expect(
      refusal(integers(Int8.self).greaterThan(127))
        == "proptastic: integers(Int8.self).greaterThan(127) has no values, because no Int8 is "
        + "greater than 127.")
    #expect(
      refusal(integers(UInt16.self).atMost(9).lessThan(0))
        == "proptastic: integers(UInt16.self).atMost(9).lessThan(0) has no values, because no "
        + "UInt16 is less than 0.")
  }

  /// The first refusal is the one said: the words after it are written, but change nothing.
  @Test func aRefusedDomainKeepsItsFirstReason() throws {
    let refused = integers(Int8.self).atLeast(5).atMost(1)
    let first = try #require(refusal(refused))
    #expect(refusal(refused.atMost(9)) == first)
    #expect(refusal(refused.greaterThan(127)) == first)
    #expect(refusal(integers(Int8.self).greaterThan(127).atLeast(0))?.contains("no Int8") == true)
    #expect(refusal(integers(Int8.self).atLeast(0)) == nil)
  }

  @Test func atRandomValuesStayInRangeAndReachBothEnds() {
    let drawn = sampled(integers(Int32.self).atLeast(-50).atMost(1000), seed: 7, count: 2000)
    #expect(drawn.allSatisfy { number in (-50...1000).contains(number) })
    #expect(drawn.contains(-50) && drawn.contains(1000) && drawn.contains(0))
    let wide = sampled(integers(Int128.self), seed: 1, count: 2000)
    #expect(wide.contains(.min) && wide.contains(.max))
    let unsigned = sampled(integers(UInt128.self), seed: 2, count: 2000)
    #expect(unsigned.contains(.max) && unsigned.contains(0))
  }

  @Test func atRandomAWideIndexReachesPast64Bits() {
    let wide = sampled(integers(UInt128.self), seed: 3, count: 600)
    let past = wide.filter { number in number > UInt128(UInt64.max) }.count
    #expect(past > 100)
    #expect(wide.filter { number in number <= 255 }.count > 150)
  }

  @Test func aWideChoicePastItsBoundsFirstLimbIsBoundedByAny() throws {
    let range = integers(UInt128.self).atMost((1 << 64) + 5)
    #expect(try replayed(range, "0 7") == (7, "0/1 7/\(UInt64.max)"))
    #expect(try replayed(range, "1 7") == ((1 << 64) + 5, "1/1 5/5"))
  }

  @Test func atRandomAWideIndexStaysWithinItsBound() {
    let bound: UInt128 = (1 << 127) + 1
    let drawn = sampled(integers(UInt128.self).atMost(bound), seed: 4, count: 3000)
    #expect(drawn.allSatisfy { number in number <= bound })
    #expect(drawn.filter { number in number > UInt128(UInt64.max) }.count > 500)
    // The bound one try in 16, and no more: a draw past it is drawn again, never cut to it.
    #expect((120..<280).contains(drawn.filter { number in number == bound }.count))
  }

  @Test func anIntegersChoicesDrawIt() {
    let digits = integers(Int8.self).atLeast(-5).atMost(3)
    #expect(digits.whole.choices(of: (-5 as Int8).key) == [8])
    #expect(digits.whole.choices(of: (2 as Int8).key) == [3])
    #expect(digits.whole.choices(of: (4 as Int8).key) == nil)
    #expect(integers(Int128.self).whole.choices(of: (0 as Int128).key) == [0, 0])
  }

  /// Decision 149: `integers(Int32.self)` the first twelve, `Int64` all of them, `UInt8` 127 and
  /// 128, and a bound only those it leaves in.
  @Test func aDomainsWidthsAreThoseInItsRangeThatArentItsEnds() throws {
    #expect(
      try widths(integers(Int32.self)) == [
        127, 128, -128, -129, 255, 256, 32_767, 32_768, -32_768, -32_769, 65_535, 65_536,
      ])
    let longs = try widths(integers(Int64.self))
    #expect(longs.count == 24)
    #expect(
      Array(longs[18...]) == [
        9_007_199_254_740_991, -9_007_199_254_740_991, 9_007_199_254_740_992,
        -9_007_199_254_740_992, 9_007_199_254_740_993, -9_007_199_254_740_993,
      ])
    #expect(try widths(integers(UInt8.self)) == [127, 128])
    #expect(try widths(integers(Int8.self)) == [])
    #expect(try widths(integers(UInt16.self)) == [127, 128, 255, 256, 32_767, 32_768])
    #expect(try widths(integers(Int32.self).atLeast(0).atMost(256)) == [127, 128, 255])
    #expect(try widths(integers(UInt128.self)).count == 15)
  }

  /// A width is only where the random draw lands: one try in 16, each as likely, and the near end
  /// keeps its own one in 16.
  @Test func atRandomAWidthComesUpOneTryIn16AndTheNearEndKeepsItsShare() {
    let drawn = sampled(integers(Int32.self), seed: 0x5eed, count: 32_000)
    func count(_ wanted: Int32) -> Int { drawn.filter { number in number == wanted }.count }
    // One in 16 for the twelve, about 167 each, and 65,536 nothing else draws.
    #expect((110..<230).contains(count(65_536)))
    #expect((1_800..<2_200).contains(count(.max)))
  }

  /// A width is the plain choice its number always takes, so it replays and shrinks as any.
  @Test func aWidthIsThePlainChoiceItsNumberTakes() throws {
    #expect(integers(Int32.self).whole.choices(of: (128 as Int32).key) == [255])
    #expect(try replayed(integers(Int32.self), "255") == (128, "255/4294967295"))
  }

  /// The near end is no width either way round: below the origin where the range reaches further
  /// above, above it where the range reaches further below.
  @Test func theNearEndIsNeverAWidthOnEitherSide() throws {
    #expect(try widths(integers(Int32.self).atLeast(-128).atMost(300)) == [127, 128, 255, 256])
    #expect(try widths(integers(Int32.self).atLeast(-300).atMost(128)) == [127, -128, -129])
  }
}

@Suite struct BooleansTests {
  @Test func booleansAreFalseThenTrue() throws {
    #expect(try replayed(booleans(), "") == (false, "0/1"))
    #expect(try replayed(booleans(), "1").value)
    let trues = sampled(booleans(), seed: 4, count: 4000).filter { value in value }.count
    #expect((1800..<2200).contains(trues))
  }
}

/// Two draws, one after the other, for a test that replays them as one.
struct Pair<First: Domain, Second: Domain>: Domain {
  let first: First
  let second: Second

  init(_ first: First, _ second: Second) {
    self.first = first
    self.second = second
  }

  func draw(_ source: Source) -> (first: First.Value, second: Second.Value) {
    (source.draw(first), source.draw(second))
  }
}

@Suite struct ExcludedIntegersTests {
  /// Values left out are stepped over by their index, so the rest draw in the same order and a
  /// shrink never lands on one (decision 92).
  @Test func aValueLeftOutIsSteppedOver() throws {
    let digits = integers(Int8.self).atLeast(-5).atMost(3)
    let withoutOne = digits.excluding(1, 100)
    #expect(try replayed(withoutOne, "1") == (-1, "1/7"))
    #expect(try replayed(withoutOne, "2") == (2, "2/7"))
    #expect(withoutOne.whole.choices(of: (1 as Int8).key) == nil)
    #expect(withoutOne.whole.choices(of: (2 as Int8).key) == [2])
    #expect(try replayed(withoutOne.excluding(-1), "1").value == 2)
  }

  @Test func aNearEndLeftOutPassesToTheNextNumberIn() {
    let digits = integers(Int8.self).atLeast(-5).atMost(3)
    #expect(digits.whole.nearEnd() == 5)
    #expect(digits.excluding(3).whole.nearEnd() == 3)
    #expect(digits.excluding(1).whole.nearEnd() == 4)
    #expect(digits.excluding(3, 2, 1).whole.nearEnd() == nil)
  }

  /// A bound said after `excluding` keeps what it left out.
  @Test func boundsKeepWhatWasLeftOut() throws {
    let noZero = integers(Int32.self).excluding(0).atLeast(-5).atMost(5)
    #expect(try replayed(noZero, "0").value == 1)
    #expect(
      try widths(integers(Int32.self).atLeast(0).atMost(300).excluding(128, 255)) == [127, 256])
  }

  @Test func leavingNoValueIsRefused() {
    #expect(
      refusal(integers(UInt8.self).atMost(1).excluding(0, 1))
        == "proptastic: integers(UInt8.self).atMost(1).excluding(0, 1) leaves no value to draw.")
    #expect(
      refusal(integers(UInt8.self).excluding(0).atMost(0))
        == "proptastic: integers(UInt8.self).excluding(0).atMost(0) leaves no value to draw.")
    #expect(refusal(integers(UInt8.self).atMost(1).excluding(0)) == nil)
  }
}

/// The widths `domain` draws, in the contract's order (decision 149).
private func widths<T>(_ domain: Integers<T>) throws -> [T] {
  try domain.whole.widths().map { index in
    try replayed(domain, limbs(of: index).map(String.init).joined(separator: " ")).value
  }
}
