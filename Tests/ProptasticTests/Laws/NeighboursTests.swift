import Foundation
import Testing

@testable import Proptastic

/// An address equal to another ignoring case, but hashed as written: equality's `hash` broken.
struct Email: Hashable, CustomStringConvertible {
  let text: String
  static func == (one: Email, other: Email) -> Bool {
    one.text.lowercased() == other.text.lowercased()
  }
  func hash(into hasher: inout Hasher) { hasher.combine(text) }
  var description: String { "Email(\(text))" }
}

/// A price equal to another within 1e-9, but hashed rounded to nine places, so two a hair apart
/// either side of a rounding hash differently.
struct Price: Hashable, CustomStringConvertible {
  let value: Double
  static func == (one: Price, other: Price) -> Bool { abs(one.value - other.value) < 1e-9 }
  func hash(into hasher: inout Hasher) { hasher.combine((value * 1e9).rounded()) }
  var description: String { "Price(\(value))" }
}

@Suite struct NeighboursTests {
  /// A double's neighbour, in the double's own type: the next one either way, or 2^k added either
  /// way, held to the bounds; NaN and the infinities have none, and leave the hint.
  @Test func aDoublesNeighbourIsTheNextOrAPowerOfTwoAway() {
    let all = doubles()
    #expect(all.near(1.0, 0) == 1.0.nextUp)
    #expect(all.near(1.0, 1) == 1.0.nextDown)
    #expect(all.near(1.0, 482) == 2.0)
    #expect(all.near(1.0, 483) == 0.0)
    #expect(all.near(.greatestFiniteMagnitude, 0) == .greatestFiniteMagnitude)
    let unit = doubles().atLeast(0).atMost(1)
    #expect(unit.near(1.0, 482) == 1.0)
    #expect(unit.near(0.0, 1).bitPattern == (0.0).bitPattern)
    // 0.0 is above a bound of -0.0, by the total order: held to it, never kept.
    let negative = doubles().atLeast(-1).atMost(-0.0)
    let tiny = Double(sign: .plus, exponent: -60, significand: 1)
    #expect(negative.near(-tiny, 2).bitPattern == (-0.0).bitPattern)
    #expect(negative.near(-0.0, 0).bitPattern == (-0.0).bitPattern)
    #expect(negative.near(-1.0, 1) == -1.0)
  }

  @Test func aFloatsNeighbourIsInItsOwnType() {
    let all = floats()
    #expect(all.near(1.0, 0) == Float(1.0).nextUp)
    #expect(all.near(1.0, 482) == 2.0)
    // 2^-60, k's least, added in float arithmetic: a normal float.
    #expect(all.near(0.0, 2) == Float(sign: .plus, exponent: -60, significand: 1))
  }

  @Test func onlyAFiniteNumberTakesAHint() {
    let all = doubles()
    for seed in UInt64(0)..<200 {
      let source = Source.random(seed)
      let plain = all.draw(source)
      let near = Source.replay(source.drawn(since: 0), hints: [0])
      let drawn = all.draw(near)
      #expect(near.tookEveryHint == plain.isFinite, "\(plain)")
      if !plain.isFinite { #expect(drawn.bitPattern == plain.bitPattern) }
    }
  }

  /// `text` as `domain` swaps it for `hint`, or nil.
  func swapped(_ domain: Strings, _ text: String, _ hint: UInt64) -> String? {
    domain.caseSwapped(Array(text.unicodeScalars), hint).map { scalars in
      String(String.UnicodeScalarView(scalars))
    }
  }

  @Test func aStringSwapsTheCaseOfTheLetterTheHintPicks() {
    let letters = strings().from("aAbB")
    #expect(swapped(letters, "xaBy", 0) == "xABy")
    #expect(swapped(letters, "xaBy", 3) == "xaby")
    // Only letters whose other case the domain draws: no `x` or `y` from this alphabet.
    let lower = strings().from("ab")
    #expect(swapped(lower, "ab", 0) == nil)
    // `ß` has no simple upper case, and `ǅ` is title case: neither swaps.
    #expect(swapped(strings(), "ßǅ1", 0) == nil)
    #expect(swapped(strings(), "ßǅé", 7) == "ßǅÉ")
    #expect(otherCase("K") == "k" && otherCase("k") == "K" && otherCase("1") == nil)
  }

  @Test func whatAStringLeavesOutItDoesntSwapTo() {
    let fewer = Letters.all(CodePoints.all).without(["A"])
    #expect(!fewer.holds("A") && fewer.holds("a"))
    #expect(Letters.alphabet(["a"]).holds("a") && !Letters.alphabet(["a"]).holds("A"))
  }

  @Test func aStringTakesAHintWhereItHasALetterToSwap() throws {
    let source = Source.replay(try Choices(parsing: "1/1 0/1").choices, hints: [0])
    let swapped = strings().from("aA").draw(source)
    #expect(swapped == "A" && source.tookEveryHint)
    let none = Source.replay([], hints: [0])
    #expect(strings().draw(none) == "" && !none.tookEveryHint)
  }

  /// Measured for decision 171: an address equal ignoring case, hashed as written, over letters,
  /// digits, `@` and `.`, is found within 100 tries.
  @Test func checkEqualsFindsAnEmailEqualIgnoringCase() async throws {
    let emails = strings().from(.letters, .digits, "@.").map(Email.init)
    let issues = await reported { reporting in
      await forAll(emails).seed(0x5eed).tries(100).checkEquals(reporting: reporting)
    }
    #expect(try #require(issues.only).hasPrefix("hash: "))
  }

  /// Measured for decision 171: an `==` within 1e-9 with a rounded hash, over doubles in [0, 1],
  /// found here within 1,000 tries.
  @Test func checkEqualsFindsDoublesAHairApart() async throws {
    let prices = doubles().atLeast(0).atMost(1).map(Price.init)
    let issues = await reported { reporting in
      await forAll(prices).seed(0x5eed).tries(1_000).checkEquals(reporting: reporting)
    }
    #expect(try #require(issues.only).hasPrefix("hash: "))
  }
}
