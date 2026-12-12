import Testing

@testable import Proptastic

/// proptastic-rs's `source/tests.rs`, ported: the same rules, the same seeds.
@Suite struct SourceTests {
  func parsed(_ text: String) throws -> Choices {
    try Choices(parsing: text)
  }

  /// The share of `count` draws `draw` makes that satisfy `test`.
  func share(_ count: Int, _ draw: () -> UInt64, where test: (UInt64) -> Bool) -> Double {
    Double((0..<count).filter { _ in test(draw()) }.count) / Double(count)
  }

  @Test func aReplayDrawsWhatTheRandomTryDrew() {
    let first = Source.random(42)
    let drawn = (0..<50).map { first.choice(UInt64($0) * 7) }
    let again = Source.replay(first.choices)
    let replayed = (0..<50).map { again.choice(UInt64($0) * 7) }
    #expect(drawn == replayed)
    #expect(again.choices == first.choices)
  }

  @Test func theSameSeedDrawsTheSameChoicesAndAnotherSeedOthers() {
    func draws(_ seed: UInt64) -> [UInt64] {
      let source = Source.random(seed)
      return (0..<20).map { _ in source.choice(.max) }
    }
    #expect(draws(7) == draws(7))
    #expect(draws(7) != draws(8))
  }

  @Test func eachChoiceIsKeptWithItsBound() {
    let source = Source.random(7)
    _ = source.choice(9)
    _ = source.flag(0.5)
    _ = source.even(4)
    #expect(source.choices.choices.map(\.bound) == [9, 1, 4])
  }

  @Test func randomChoicesStayWithinTheirBounds() {
    let source = Source.random(3)
    for bound: UInt64 in [0, 1, 2, 3, 4, 10, 255, 256, 1000, .max - 1] {
      for _ in 0..<500 {
        #expect(source.choice(bound) <= bound)
        #expect(source.even(bound) <= bound)
      }
    }
  }

  @Test func aReplayPastItsChoicesDrawsZero() throws {
    let source = Source.replay(try parsed("5/9"))
    #expect(source.choice(9) == 5)
    #expect(source.choice(9) == 0)
    let flag = source.flag(0.5)
    #expect(!flag)
    #expect(source.even(9) == 0)
    #expect(source.choices.text == "5/9 0/9 0/1 0/9")
  }

  @Test func aReplayedValuePastItsBoundIsClampedToIt() throws {
    let source = Source.replay(try parsed("13/20 7 3/3 2/2"))
    #expect(source.choice(9) == 9)
    // A replayed flag is its choice, whatever its chance.
    let flag = source.flag(0.0)
    #expect(flag)
    #expect(source.even(1) == 1)
    #expect(source.even(5) == 2)
    #expect(source.choices.text == "9/9 1/1 1/1 2/5")
  }

  @Test func randomChoicesLeanToTheBoundAndToSmallValues() {
    let source = Source.random(11)
    let draw = { source.choice(.max) }
    // The bound one time in 16; up to 3 five times in 16; up to 255 five times; any five times.
    #expect((0.05..<0.075).contains(share(32_000, draw, where: { $0 == .max })))
    #expect((0.29..<0.335).contains(share(32_000, draw, where: { $0 <= 3 })))
    #expect((0.29..<0.335).contains(share(32_000, draw, where: { (4...255).contains($0) })))
    #expect(
      (0.29..<0.335).contains(share(32_000, draw, where: { (256..<UInt64.max).contains($0) })))
  }

  @Test func aLeaningChoiceUnderASmallBoundTakesEveryValue() {
    let source = Source.random(5)
    var seen = [Int](repeating: 0, count: 6)
    for _ in 0..<6000 { seen[Int(source.choice(5))] += 1 }
    #expect(seen.allSatisfy { $0 > 300 }, "\(seen)")
    // The bound comes up more often than its share, as the edge it is.
    #expect(seen[5] > seen[4], "\(seen)")
  }

  @Test func anEvenChoiceTakesEveryValueAlike() {
    let source = Source.random(9)
    var seen = [Int](repeating: 0, count: 4)
    for _ in 0..<8000 { seen[Int(source.even(3))] += 1 }
    #expect(seen.allSatisfy { (1800..<2200).contains($0) }, "\(seen)")
    let wide = Source.random(10)
    #expect((0.45..<0.55).contains(share(4000, { wide.even(.max) }, where: { $0 > .max / 2 })))
  }

  @Test func anEvenChoiceHasNoBiasTowardSmallValues() {
    // A bound just past half of 2^64 is where a remainder would draw the low half twice as often.
    let bound = UInt64.max / 2 + UInt64.max / 4
    let source = Source.random(12)
    #expect((0.47..<0.53).contains(share(8000, { source.even(bound) }, where: { $0 <= bound / 2 })))
  }

  @Test func anEvenChoiceIsRedrawnWhereAProductWouldFavourSomeValues() {
    // Under 3 * 2^62 values, a draw kept without redrawing gives every third value two of the 64
    // bits' patterns where the rest get one: half the draws would be a multiple of 3.
    let bound = 3 * (UInt64(1) << 62) - 1
    let source = Source.random(13)
    #expect((0.30..<0.37).contains(share(9000, { source.even(bound) }, where: { $0 % 3 == 0 })))
  }

  @Test func aFlagComesUpTrueWithItsChance() {
    let source = Source.random(1)
    func flags(_ chance: Double) -> Double {
      share(4000, { source.flag(chance) ? 1 : 0 }, where: { $0 == 1 })
    }
    #expect(flags(0.0) == 0.0)
    #expect(flags(1.0) == 1.0)
    #expect((0.45..<0.55).contains(flags(0.5)))
    #expect((0.08..<0.12).contains(flags(0.1)))
  }

  /// A flag is true only when the unit drawn is below its chance: drawn exactly at it, false.
  @Test func aFlagIsTrueOnlyBelowItsChance() {
    var random = SplitMix64(seed: 21)
    let unit = random.unit()
    let atIt = Source.random(21)
    let flagAtIt = atIt.flag(unit)
    #expect(!flagAtIt)
    let past = Source.random(21)
    let flagPast = past.flag(unit.nextUp)
    #expect(flagPast)
  }

  @Test func aUnitIsBelowOneAndSpreadFromZero() {
    var random = SplitMix64(seed: 4)
    let units = (0..<4000).map { _ in random.unit() }
    #expect(units.allSatisfy { (0.0..<1.0).contains($0) })
    let mean = units.reduce(0, +) / Double(units.count)
    #expect((0.48..<0.52).contains(mean))
  }

  /// The first outputs of SplitMix64 from seed 0, as its reference implementation gives them.
  @Test func splitMixWalksFromItsSeedAsPublished() {
    var random = SplitMix64(seed: 0)
    #expect(random.next() == 0xE220_A839_7B1D_CDAF)
    #expect(random.next() == 0x6E78_9E6A_A1B9_65F4)
    #expect(mixed(0) == 0)
    #expect(mixed(1) == 0x5692_161D_100B_05E5)
  }

  @Test func upToTheLargestBoundIsAnyValue() {
    var bounded = SplitMix64(seed: 6)
    var plain = SplitMix64(seed: 6)
    #expect(bounded.upTo(.max) == plain.next())
    #expect(bounded.upTo(0) == 0)
  }
}
