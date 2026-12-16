// Every value: `.exhaustively()` runs each of a small domain's values once, and a random pass
// says when it could have.
import Proptastic
import ProptasticMacros
import Testing

@Arbitrary enum Side {
  case buy, sell
}

/// The fee in cents: 1 a lot, waived for an urgent buy of up to 2 lots.
func fee(_ side: Side, _ lots: Int, _ urgent: Bool) -> Int {
  side == .buy && urgent && lots < 2 ? 0 : lots
}

@Suite struct EveryValueTests {
  // snippet: exhaustively-fee
  @Test func aFeeIsNeverMoreThanALotEach() async {
    let lots = integers().atLeast(1).atMost(10)
    await forAll(any(Side.self), lots, booleans())
      .exhaustively()
      .check { side, lots, rush in #expect(fee(side, lots, rush) <= lots) }
  }
  // end snippet

  // snippet: exhaustively-hint
  @Test func aFeeIsNeverMoreThanALot() async {
    let lots = integers().atLeast(1).atMost(10)
    await forAll(lots, booleans()).check { lots, rush in
      #expect(fee(.sell, lots, rush) <= lots)
    }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct EveryValueFailingTests {
  // snippet: exhaustively-waived
  @Test func anUrgentBuyOfUpToTwoLotsIsFree() async {
    await forAll(integers().atLeast(1).atMost(10))
      .exhaustively()
      .check { lots in #expect(lots > 2 || fee(.buy, lots, true) == 0) }
  }
  // end snippet

  // snippet: exhaustively-too-many
  @Test func aFeeIsNeverMoreThanALotForAnyCount() async {
    await forAll(integers().atLeast(1), booleans())
      .exhaustively()
      .check { lots, rush in #expect(fee(.sell, lots, rush) <= lots) }
  }
  // end snippet
}
