import Testing

@testable import Proptastic

@Suite struct HowSureTests {
  @Test(arguments: [
    (HowSure.bound(100), "3"), (HowSure.bound(30), "9.6"), (0.95, "95"), (0.03, "3"),
    (0.0301, "3.1"), (0.995, "100"), (0.000_123_4, "0.013"), (1.0, "100"), (1e-12, "0.00000000011"),
  ])
  func aBoundIsRoundedUpToTwoFigures(share: Double, written: String) {
    #expect(HowSure.under(share) == written)
  }

  @Test func theLineSaysHowManyTriesAndTheBoundOnTheShareThatFails() {
    let pointed = Pointed()
    #expect(
      HowSure.told(1, pointed: pointed)
        == "\n  how sure: 0 of 1 try failed, so under 95% of inputs drawn this way fail it (95% "
        + "confidence)\n       why: https://docs.proptastic.io/concepts/how-sure-is-a-pass/")
    #expect(
      HowSure.told(1_000, pointed: pointed)
        == "\n  how sure: 0 of 1,000 tries failed, so under 0.3% of inputs drawn this way fail it "
        + "(95% confidence)")
    #expect(HowSure.told(0, pointed: Pointed()).isEmpty)
  }
}
