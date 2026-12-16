import Testing

@testable import Proptastic

@Suite struct SharesTests {
  @Test func aShareIsWrittenToThreeFiguresHalfUp() {
    #expect(Shares.exact(581.0 / 6_400.0) == "9.08")
    #expect(Shares.exact(0.1) == "10")
    #expect(Shares.exact(0.029513) == "2.95")
    #expect(Shares.exact(1.0) == "100")
    #expect(Shares.exact(0.0) == "0")
    #expect(Shares.exact(1.0 / 400.0) == "0.25")
    #expect(Shares.exact(0.00002) == "0.002")
    #expect(Shares.exact(0.99999) == "100")
    #expect(Shares.exact(0.12345) == "12.3")
    #expect(Shares.exact(0.000_062_5) == "0.00625")
    #expect(Shares.exact(0.012_345) == "1.23")
    #expect(Shares.exact(0.012_355) == "1.24")
  }

  @Test func aNumberIsWrittenToOnePlaceHalfUpFromItsShortestForm() {
    #expect(Shares.onePlace(71.0) == "71.0")
    #expect(Shares.onePlace(0.25) == "0.3")
    #expect(Shares.onePlace(0.15) == "0.2")
    #expect(Shares.onePlace(0.04) == "0.0")
    #expect(Shares.onePlace(0.05) == "0.1")
    #expect(Shares.onePlace(100.0) == "100.0")
    #expect(Shares.onePlace(33.333_333) == "33.3")
    #expect(Shares.onePlace(0.0) == "0.0")
    #expect(Shares.onePlace(1e-50) == "0.0")
    #expect(Shares.onePlace(1.2) == "1.2")
    #expect(Shares.onePlace(2.25) == "2.3")
    #expect(Shares.onePlace(8.94) == "8.9")
  }

  @Test func aChanceIsOneInSoManyToTwoFiguresRoundedDown() {
    #expect(Shares.times(1e-9) == "1,000,000,000")
    #expect(Shares.times(1.0 / 2_150.0) == "2,100")
    #expect(Shares.times(1.0) == "1")
    #expect(Shares.times(0.5) == "2")
    #expect(Shares.times(0.7) == "1")
    #expect(Shares.times(0.05) == "20")
    #expect(Shares.times(0.003) == "330")
    #expect(Shares.times(0.01) == "100")
    #expect(Shares.times(1e-300) == "1" + String(repeating: ",000", count: 100))
  }

  @Test func theShortestFormIsReadAsDigitsAndAPower() {
    #expect(Shares.shortest(71.0) == (71, 1))
    #expect(Shares.shortest(0.025) == (25, -2))
    #expect(Shares.shortest(1e-9) == (1, -9))
    #expect(Shares.shortest(1.5e20) == (15, 20))
    #expect(Shares.shortest(0.0) == (0, 0))
  }

  @Test func digitsAreGroupedInThousands() {
    #expect(Shares.groupedDigits("1") == "1")
    #expect(Shares.groupedDigits("999") == "999")
    #expect(Shares.groupedDigits("1000") == "1,000")
    #expect(Shares.groupedDigits("1234567") == "1,234,567")
  }
}
