import Foundation
import Testing

@testable import Proptastic

/// The decimal `text` says.
private func decimal(_ text: String) -> Decimal {
  Decimal(string: text) ?? .nan
}

/// What `domain` draws from `choices`, as Java's `BigDecimal` writes it, its places kept.
private func drawn(_ decimals: Decimals, _ choices: String) throws -> String {
  try replayed(domain { source in decimals.shape.draw(source) }, choices).value.description
}

private let max = UInt64.max

@Suite struct DecimalsTests {
  /// What Java's `DecimalDomain` draws from each text's choices, printed by Java's edition: the
  /// edge flag, an edge's kind, the places, then the unscaled value's index.
  @Test func aDecimalDrawsFromItsChoicesAsJavasEditionDoes() throws {
    let goldens = [
      ("", "0"), ("0 2 1", "0.01"), ("0 2 2", "-0.01"), ("1 0 0 0", "0.0000000000"),
      ("1 1 1 3", "0.25"), ("1 2 1 3", "0.0000000002"), ("1 3 0 4", "-2.0"),
      ("0 10 \(max)", "-922337203.6854775808"), ("0 0 \(max - 1)", "-9223372036854775807"),
    ]
    for (choices, wanted) in goldens {
      #expect(try drawn(decimals(), choices) == wanted, "\(choices)")
    }
    for (choices, wanted) in [("1 1 2 5", "0.03"), ("1 0 1 1", "0.00"), ("0 5 7", "0.04")] {
      #expect(try drawn(decimals().places(2), choices) == wanted, "\(choices)")
    }
    let bounded = decimals().atLeast(0).atMost(1_000).places(2)
    for (choices, wanted) in [
      ("", "0"), ("0 1 3", "0.3"), ("0 2 \(max)", "1000.00"), ("1 1 0 7", "7.5"),
    ] {
      #expect(try drawn(bounded, choices) == wanted, "\(choices)")
    }
    #expect(try replayed(decimals(), "").choices == "0/0 0/10 0/\(max)")
  }

  @Test func aDecimalIsFoundationsWhichKeepsTheValueNotThePlaces() throws {
    #expect(try replayed(decimals(), "0 2 2").value == decimal("-0.01"))
    #expect(try replayed(decimals(), "1 3 0 4").value == -2)
    #expect(try replayed(decimals(), "0 0 \(max - 1)").value == Decimal(-Int64.max))
    #expect(try replayed(decimals(), "0 0 \(max)").value == Decimal(Int64.min))
  }

  /// Decision 158: a tie further along, its place a choice after the value, the nearest first;
  /// just below a tie; a negative tie; and the digits a hundred times over at no places, each from
  /// `1.2`, whose unscaled 12 is index 23.
  @Test func theLaterEdgesAreTiesFurtherAlongBelowNegativeAndAHundredTimes() throws {
    let four = decimals().places(4)
    #expect(try drawn(four, "1 4 1 23 0") == "1.205")
    #expect(try drawn(four, "1 4 1 23 1") == "1.2005")
    #expect(try replayed(four, "1 4 1 23 1").choices == "1/1 4/7 1/4 23/\(max) 1/1")
    #expect(try drawn(four, "1 5 1 23") == "1.2499")
    #expect(try replayed(four, "1 5 1 23 1").choices == "1/1 5/7 1/4 23/\(max)")
    #expect(try drawn(four, "1 6 1 23") == "-1.25")
    #expect(try drawn(four, "1 7 1 23") == "1200")
    #expect(try drawn(four, "1 7 0 1") == "100")
    let cents = decimals().places(2)
    #expect(try replayed(cents, "1 4 1 23 1").choices == "1/1 4/7 1/2 23/\(max)")
    #expect(try drawn(cents, "1 4 1 23") == "1.2")
    #expect(try drawn(cents, "1 5 1 23") == "1.24")
    #expect(try drawn(cents, "1 5 2 23") == "0.12")
    let three = decimals().places(3)
    #expect(try replayed(three, "1 4 1 23 5").choices == "1/1 4/7 1/3 23/\(max) 0/0")
    #expect(try drawn(three, "1 4 1 23") == "1.205")
    let most = decimals().places(28)
    #expect(try drawn(most, "1 4 0 \(max - 2) 26") == "9223372036854775807")
    #expect(try drawn(most, "1 5 0 \(max - 2)") == "9223372036854775807")
    #expect(try drawn(decimals().atLeast(0).places(2), "1 6 1 3") == "0.3")
    #expect(try drawn(decimals().atMost(10).places(2), "1 7 1 23") == "1.2")
  }

  @Test func theFirstEdgesAreZeroTiesAndTheValuesDigits() throws {
    let cents = decimals().places(2).shape
    let edge = { (kind: UInt64, unscaled: Int128, scale: Int) in
      cents.edge(kind, Scaled(unscaled: unscaled, scale: scale), 0)?.description
    }
    #expect(edge(0, 7, 0) == "0.00")
    #expect(edge(1, 7, 1) == "0.75")
    #expect(edge(2, 7, 0) == "0.07")
    #expect(edge(3, 7, 1) == "0.70")
    #expect(try drawn(decimals().places(2), "1 1 2 13") == "0.07")
    #expect(try drawn(decimals().places(2), "1 3 2 13") == "0.07")
    #expect(try drawn(decimals().places(2), "1 3 0 \(max - 1)") == "-9223372036854775807")
    #expect(try drawn(decimals().atMost(1).places(2), "1 1 0 1") == "1")
  }

  @Test func boundsHoldAndExclusiveOnesLeaveTheirValueOut() {
    let above = sampled(decimals().greaterThan(decimal("0.05")).places(1), seed: 1, count: 500)
    #expect(above.allSatisfy { amount in amount >= decimal("0.1") })
    let below = sampled(decimals().lessThan(decimal("-0.05")).places(1), seed: 1, count: 500)
    #expect(below.allSatisfy { amount in amount <= decimal("-0.1") })
    let atMost = sampled(decimals().atMost(decimal("0.15")).places(1), seed: 1, count: 500)
    #expect(
      atMost.allSatisfy { amount in amount <= decimal("0.1") } && atMost.contains(decimal("0.1")))
    let atLeast = sampled(decimals().atLeast(decimal("-0.15")).places(1), seed: 1, count: 500)
    #expect(
      atLeast.allSatisfy { amount in amount >= decimal("-0.1") }
        && atLeast.contains(decimal("-0.1")))
  }

  @Test func boundsHoldAtEveryPlace() {
    #expect(
      refusal(decimals().greaterThan(1).lessThan(2).places(0))?.hasSuffix(
        "no values with at most 0 places") == true)
    let between = sampled(decimals().greaterThan(1).lessThan(2).places(1), seed: 1, count: 200)
    #expect(between.allSatisfy { amount in amount > 1 && amount < 2 })
    let fine = sampled(decimals().atLeast(0).places(60), seed: 1, count: 200)
    #expect(fine.allSatisfy { amount in amount >= 0 })
    let tiny = decimals().atLeast(decimal("1e-60")).atMost(decimal("2e-60")).places(60)
    #expect(sampled(tiny, seed: 1, count: 50).allSatisfy { amount in amount >= decimal("1e-60") })
  }

  @Test func boundsPast64BitsPlacesPast128OrNoValuesAreRefused() {
    #expect(
      refusal(decimals().atMost(decimal("1e27"))) == """
        proptastic: decimals().atMost(1000000000000000000000000000) needs an unscaled value past \
        64 bits at 0 places, the most one choice holds: bound it within \
        ±9,223,372,036,854,775,807 at that scale, or draw fewer places
        """)
    #expect(
      refusal(decimals().atLeast(decimal("-1e27")))?.contains("past 64 bits at 0 places") == true)
    #expect(
      refusal(decimals().atMost(decimal("1e60")).atLeast(decimal("-1e60")))?.contains(
        "past 64 bits at 0 places") == true)
    #expect(
      refusal(decimals().atLeast(decimal("0.001")).atMost(decimal("0.002")).places(2))
        == "proptastic: decimals().atLeast(0.001).atMost(0.002).places(2) has no values with at most 2 places"
    )
    #expect(
      refusal(decimals().places(129))
        == "proptastic: decimals().places(129) draws from 0 to 128 places, the most a Decimal holds"
    )
    #expect(refusal(decimals().places(-1))?.contains("from 0 to 128 places") == true)
    #expect(refusal(decimals().places(128)) == nil)
    #expect(refusal(decimals().places(129).places(2)) == refusal(decimals().places(129)))
  }

  @Test func anEndIsScaledIntoTheRange() {
    let end = { (text: String, inclusive: Bool) in End(value: decimal(text), inclusive: inclusive) }
    #expect(end("1.25", true).scaled(1, lower: true) == 13)
    #expect(end("1.25", true).scaled(1, lower: false) == 12)
    #expect(end("-1.25", true).scaled(1, lower: true) == -12)
    #expect(end("-1.25", true).scaled(1, lower: false) == -13)
    #expect(end("1.2", false).scaled(2, lower: true) == 121)
    #expect(end("1.2", false).scaled(2, lower: false) == 119)
    #expect(end("1000", true).scaled(2, lower: true) == 100_000)
    #expect(end("0", true).scaled(60, lower: true) == 0)
    #expect(end("1e-60", true).scaled(2, lower: true) == 1)
    #expect(end("-1e-60", true).scaled(2, lower: false) == -1)
    #expect(end("-1e-60", true).scaled(2, lower: true) == 0)
    #expect(end("1e30", true).scaled(10, lower: true) == .max)
    #expect(end("-1e30", true).scaled(10, lower: false) == -.max)
    #expect(end("1e2", true).scaled(40, lower: true) == .max)
    #expect(end("123e30", true).scaled(8, lower: true) == .max)
    #expect(end("-123e30", true).scaled(8, lower: true) == .min)
    #expect(end("170141183460469231731687303715884105728", true).scaled(0, lower: true) == .max)
  }

  @Test func aScaledValueIsWrittenWithItsPlaces() {
    #expect(Scaled(unscaled: 5, scale: 3).description == "0.005")
    #expect(Scaled(unscaled: -125, scale: 2).description == "-1.25")
    #expect(Scaled(unscaled: 0, scale: 0).description == "0")
    #expect(Scaled(unscaled: 1200, scale: 0).description == "1200")
    #expect(power(38) == 100_000_000_000_000_000_000_000_000_000_000_000_000 && power(39) == nil)
  }

  @Test func aValueIsHeldWithinItsBoundsEachEndAsItsWordSays() throws {
    let closed = decimals().atLeast(1).atMost(2).places(2).shape
    let open = decimals().greaterThan(1).lessThan(2).places(2).shape
    for (unscaled, inClosed, inOpen) in [
      (100, true, false), (150, true, true), (200, true, false), (99, false, false),
      (201, false, false),
    ] {
      let value = Scaled(unscaled: Int128(unscaled), scale: 2)
      #expect(closed.held(value) == inClosed && open.held(value) == inOpen, "\(value)")
    }
    #expect(!closed.held(Scaled(unscaled: 1_000, scale: 3)))
    #expect(try drawn(decimals().atLeast(1).atMost(1).places(0), "") == "1")
    #expect(End(value: decimal("1.25"), inclusive: false).scaled(1, lower: true) == 13)
    #expect(End(value: decimal("1.25"), inclusive: false).scaled(1, lower: false) == 12)
    #expect(Scaled(unscaled: -5, scale: 1).decimal == decimal("-0.5"))
  }
}
