// "A type from another library": swift-money's amounts, drawn as proptastic's own values and
// mapped to theirs, each domain saying how its values are written.
import Foundation
import Proptastic
import SwiftMoneyCore
import Testing

// snippet: foreign-money
let currencies: [Currency] = [.usd, .jpy, .gbp, .bhd, .kwd]

/// An amount drawn as minor units: always valid for its currency.
func money() -> some Domain<Money> {
  domain(elements(currencies), minorUnits(1_000_000_000)) { currency, minor in
    Money(minorUnits: minor, currency: currency)
  }
  .writtenAs { amount in
    let code = "\(amount.currency.code)".lowercased()
    return "Money(minorUnits: \(minorUnits(of: amount)), currency: .\(code))"
  }
}

func minorUnits(_ most: Int64) -> some Domain<Int64> {
  integers(Int64.self).atLeast(-most).atMost(most)
}

/// The amount's count of minor units, which an `Int64` always holds.
func minorUnits(of amount: Money) -> Int64 {
  Int64(minorUnitsOf: amount) ?? 0
}
// end snippet

@Suite struct AnotherLibraryTests {
  // snippet: foreign-money-properties
  @Test func addingThenTakingAwayGivesTheAmountBack() async {
    await forAll(money(), minorUnits(1_000_000)).check { amount, minor in
      let other = Money(minorUnits: minor, currency: amount.currency)

      let back = try amount + other - other
      #expect(back == amount)
    }
  }

  @Test func aSplitSumsBackToTheWhole() async {
    await forAll(money(), 1...12).check { amount, parts in
      let split = amount.split(into: try #require(PartCount(exactly: parts)))
      let shares = Array(split.amounts)

      var total = Money(minorUnits: 0, currency: amount.currency)
      for share in shares {
        total = try total + share
      }
      #expect(total == amount)
      let minor = shares.map(minorUnits(of:))
      let (least, most) = (try #require(minor.min()), try #require(minor.max()))
      #expect(most - least <= 1)
    }
  }

  @Test func roundingAFeeKeepsTheCurrencysPlaces() async {
    // a rate from 0 to 1 in basis points, a ten-thousandth each
    await forAll(money(), 0...10_000).check { amount, points in
      // a fee is a whole number of minor units: its type holds no fraction of one
      let fee = amount.applying(.basisPoints(points)).rounded(.toNearestOrEven)

      // in ten-thousandths of a minor unit
      let exact = minorUnits(of: amount) * Int64(points)
      let off = abs(minorUnits(of: fee) * 10_000 - exact)
      #expect(off <= 5_000)
    }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct AnotherLibraryFailingTests {
  // snippet: foreign-money-fee
  @Test func aFeeIsNeverZero() async {
    await forAll(money().filter { amount in !amount.isZero }).check { amount in
      let fee = amount.applying(.percent(1)).rounded(.toNearestOrEven)
      #expect(!fee.isZero)
    }
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
