import Testing

@testable import Proptastic

@Suite struct ComparisonsTests {
  typealias Comparisons = Search.Comparisons
  typealias Compared = Search.Compared

  func constant(_ width: Int, _ left: UInt64, _ right: UInt64) -> Compare {
    Compare(width: width, constant: true, left: left, right: right)
  }

  func compared(_ bits: UInt64, _ width: Int) -> Compared {
    Compared(bits: bits, width: width)
  }

  /// A value drawn from `domain`, the comparisons' one value put in, then drawn again.
  func redrawn<D: Domain>(_ comparisons: Comparisons, _ domain: D, seed: UInt64) -> D.Value {
    let source = Source.random(1)
    _ = source.draw(domain)
    var random = Splittable(seed: seed)
    let into = comparisons.put(into: Search.Input(drawn: source), &random)
    return Source.replay(into.written).draw(domain)
  }

  /// Whether the seed's stream leaves a value as written: its second draw, of two, is 1.
  func unswapped(_ seed: UInt64) -> Bool {
    var random = Splittable(seed: seed)
    _ = random.below(1)
    return random.below(2) != 0
  }

  @Test func anInputCountsTheConstantsItComparedWithOnceAndBothSidesOfTheRest() {
    var comparisons = Comparisons()
    comparisons.add([
      constant(1, 0xCA, 7), constant(1, 0xCA, 8),
      Compare(width: 4, constant: false, left: 5, right: 6), constant(0, 9, 8),
    ])
    comparisons.add([constant(1, 0xCA, 7)])
    #expect(comparisons.kept == 3)
    #expect(comparisons.count(of: compared(0xCA, 1)) == 2)
    #expect(
      comparisons.count(of: compared(5, 4)) == 1 && comparisons.count(of: compared(6, 4)) == 1)
    #expect(comparisons.ranked == [compared(0xCA, 1), compared(5, 4), compared(6, 4)])
  }

  @Test func aComparisonOfAValueWithItselfCountsNothing() {
    var comparisons = Comparisons()
    comparisons.add([
      constant(8, 6, 6), Compare(width: 8, constant: false, left: 0x5eed, right: 0x5eed),
      constant(1, 0xCA, 3),
    ])
    #expect(comparisons.kept == 1 && comparisons.count(of: compared(0xCA, 1)) == 1)
  }

  @Test func pastTheMostTheLeastComparedGoAndAChangePicksAmongTheTop() {
    var comparisons = Comparisons()
    for value in 0..<UInt64(Comparisons.most) {
      comparisons.add([constant(8, value, .max)])
    }
    comparisons.add([constant(8, 7, .max)])
    comparisons.add([constant(8, 1 << 40, .max)])
    #expect(comparisons.kept == Comparisons.most)
    // The least compared, the lowest of them, went: 0, then the one just added was the next.
    #expect(comparisons.count(of: compared(0, 8)) == nil)
    #expect(comparisons.count(of: compared(1 << 40, 8)) == 1)
    let ranked = comparisons.ranked
    #expect(ranked.count == Comparisons.top)
    #expect(ranked.first == compared(7, 8) && ranked[1] == compared(1, 8))
    #expect(ranked.last == compared(16, 8))
  }

  /// Past the most, the values an input compared are counted lowest first: a value already there
  /// is counted before a new one higher than it pushes the least compared out, so it stays.
  @Test(arguments: 1...8)
  func anInputsValuesAreCountedLowestFirst(old: UInt64) {
    var comparisons = Comparisons()
    comparisons.add([constant(8, old, .max)])
    for value in 100..<UInt64(99 + Comparisons.most) {
      comparisons.add([constant(8, value, .max)])
      comparisons.add([constant(8, value, .max)])
    }
    comparisons.add([constant(8, old, .max), constant(8, 50 + old, .max)])
    #expect(comparisons.count(of: compared(old, 8)) == 2)
    #expect(comparisons.count(of: compared(50 + old, 8)) == nil)
  }

  @Test func aValueIsSwappedAtItsWidth() {
    #expect(compared(0xCAFE_F00D, 4).swapped == compared(0x0DF0_FECA, 4))
    #expect(compared(0xCAFE, 2).swapped == compared(0xFECA, 2))
    #expect(compared(0xCA, 1).swapped == compared(0xCA, 1))
    #expect(compared(0x0123_4567_89AB_CDEF, 8).swapped == compared(0xEFCD_AB89_6745_2301, 8))
    #expect(compared(0x1CA, 9).swapped == compared(0xCA01_0000_0000_0000, 9))
  }

  /// A compared number goes into an integer's choice as the choice that draws it, not as the
  /// choice itself: 1,000 is choice 1,999 of an `Int32` and -1,000 choice 2,000, as their choices
  /// go 0, 1, -1, 2…
  @Test(arguments: [1_000, -1_000] as [Int64])
  func aComparedNumberGoesIntoAnIntegerAsTheNumberItIs(number: Int64) {
    var comparisons = Comparisons()
    comparisons.add([constant(4, UInt64(UInt32(truncatingIfNeeded: number)), 0)])
    let seeds = (0..<40).filter(unswapped)
    #expect(seeds.count > 10)
    for seed in seeds {
      #expect(redrawn(comparisons, integers(Int32.self), seed: seed) == Int32(number))
      #expect(redrawn(comparisons, integers(Int64.self), seed: seed) == number)
      let between = integers(Int32.self).atLeast(-5_000).atMost(2_000)
      #expect(redrawn(comparisons, between, seed: seed) == Int32(number))
    }
  }

  @Test func aByteGoesInAsItIsReadSignedOrNot() {
    var byte = Comparisons()
    byte.add([constant(1, 0xCA, 0)])
    #expect(redrawn(byte, integers(UInt8.self), seed: 3) == 0xCA)
    #expect(redrawn(byte, integers(Int8.self), seed: 3) == -54)
    // A number no reading of puts in the range leaves the input as it was.
    var wide = Comparisons()
    wide.add([constant(4, 70_000, 0)])
    let drawn = Source.random(1).draw(integers(UInt8.self))
    #expect(redrawn(wide, integers(UInt8.self), seed: 3) == drawn)
  }

  @Test func aRangeReadsAComparedNumberSignedThenUnsigned() {
    let bytes = Whole(min: 0, max: 255, zero: 0)
    #expect(bytes.choice(compared: compared(0xCA, 1)) == 0xCA)
    #expect(bytes.choice(compared: compared(0xFFFF_FFCA, 4)) == nil)
    #expect(bytes.choice(compared: compared(0x1CA, 1)) == 0xCA)
    // An `Int8`'s keys: its least is the top bit less 128.
    let signed = Whole(min: signBit - 128, max: signBit + 127, zero: signBit)
    #expect(signed.choice(compared: compared(0xFF, 1)) == 2)
    #expect(signed.choice(compared: compared(0xFFFF_FFFF, 4)) == 2)
    #expect(signed.choice(compared: compared(0x7F, 1)) == 253)
    let wide = Whole(min: 0, max: .max, zero: 1 << 127)
    #expect(wide.choice(compared: compared(1, 8)) == nil)
  }

  /// A byte read and compared signed keeps -54: it goes into a byte's choice as 0xCA, under every
  /// seed, as into each wider choice in two's complement.
  @Test func aNegativeComparedNumberGoesInInTwosComplement() throws {
    var comparisons = Comparisons()
    comparisons.add([constant(4, 0xFFFF_FFCA, 0)])
    let from = try input("1/1 0/255 0/9")
    for seed in 0..<50 as Range<UInt64> {
      var random = Splittable(seed: seed)
      // The flag and the choice of 0 to 9 can't hold it; swapped, nothing can.
      let text = comparisons.put(into: from, &random).written.text
      #expect(["1/1 202/255 0/9", "1/1 0/255 0/9"].contains(text))
    }
  }

  /// A compared value, a choice's bound, and the choice it goes in as, if any.
  struct Fit: Sendable, CustomTestStringConvertible {
    let value: Compared
    let bound: UInt64
    let choice: UInt64?

    init(_ bits: UInt64, _ width: Int, _ bound: UInt64, _ choice: UInt64?) {
      value = Compared(bits: bits, width: width)
      self.bound = bound
      self.choice = choice
    }

    var testDescription: String { "\(value.bits) at \(value.width) into \(bound)" }
  }

  @Test(
    arguments: [
      Fit(0xCA, 1, 0xFFFF, 0xCA), Fit(0xFFCA, 2, 0xFF, 0xCA), Fit(0xFFCA, 2, 0xFFFF, 0xFFCA),
      Fit(0xFFFF_FFCA, 4, 0xFFFF, 0xFFCA), Fit(0xFFFF_FFCA, 4, .max, 0xFFFF_FFCA),
      Fit(.max - 53, 8, 0xFFFF_FFFF, 0xFFFF_FFCA), Fit(.max - 53, 8, .max, .max - 53),
      Fit(0xFF80, 2, 0xFF, 0x80), Fit(0xFF7F, 2, 0xFF, nil), Fit(0xFF7F, 2, 0xFFF, nil),
      Fit(1 << 63, 8, .max, 1 << 63), Fit(0xFFFF, 2, 999, nil), Fit(7, 2, 999, 7),
      Fit(7, 2, 7, 7), Fit(0x7FFF, 2, 999, nil), Fit(1, 1, 1, nil), Fit(300, 2, 255, nil),
      Fit(0x7FFF_FFFF, 4, 0xFFFF, nil), Fit(0x100, 1, 0xFF, nil),
    ])
  func aValueGoesIntoAChoiceAsItIsOrInTwosComplement(fit: Fit) {
    #expect(Comparisons.raw(fit.value, bound: fit.bound) == fit.choice)
  }

  @Test func nothingToPutInOrNowhereToPutItLeavesTheInputAsItWas() throws {
    let from = try input("1/1 0/1")
    var random = Splittable(seed: 1)
    let empty = Comparisons()
    #expect(empty.isEmpty)
    #expect(empty.put(into: from, &random) == from)
    var comparisons = Comparisons()
    comparisons.add([constant(1, 7, 0)])
    #expect(!comparisons.isEmpty)
    #expect(comparisons.put(into: from, &random) == from)
  }

  @Test func aValueGoesIntoAnyOfTheChoicesItFits() throws {
    var comparisons = Comparisons()
    comparisons.add([constant(1, 7, 0)])
    let from = try input("0/9 0/1 0/255 0/3")
    var places: Set<Int> = []
    for seed in 0..<60 as Range<UInt64> {
      var random = Splittable(seed: seed)
      let into = comparisons.put(into: from, &random)
      places.formUnion(into.choices.indices.filter { into.choices[$0].value == 7 })
    }
    #expect(places == [0, 2])
  }

  @Test func aWideValueIsTriedAsWrittenAndByteSwapped() throws {
    var comparisons = Comparisons()
    comparisons.add([constant(2, 0x0102, 0)])
    let from = try input("0/65535")
    var values: Set<UInt64> = []
    for seed in 0..<40 as Range<UInt64> {
      var random = Splittable(seed: seed)
      values.insert(comparisons.put(into: from, &random).choices[0].value)
    }
    #expect(values == [0x0102, 0x0201])
  }
}
