import Testing

@testable import Proptastic

/// A finite `Double` and `Float` print as JDK 19 and later print them (decision 195).
@Suite struct JavaDecimalTests {
  @Test func zeroKeepsItsSign() {
    #expect(JavaDecimal.text(0.0) == "0.0")
    #expect(JavaDecimal.text(-0.0) == "-0.0")
    #expect(JavaDecimal.text(Float(-0.0)) == "-0.0")
    #expect(JavaDecimal.text(Float(0)) == "0.0")
  }

  /// 10^-3 is the last value written out and 10^7 the first in E notation; the doubles either
  /// side of each go the other way.
  @Test func theLayoutTurnsAtATenThousandthAndTenMillion() {
    #expect(JavaDecimal.text(0.001) == "0.001")
    #expect(JavaDecimal.text(0.001.nextDown) == "9.999999999999998E-4")
    #expect(JavaDecimal.text(0.0015) == "0.0015")
    #expect(JavaDecimal.text(1e7) == "1.0E7")
    #expect(JavaDecimal.text(1e7.nextDown) == "9999999.999999998")
    #expect(JavaDecimal.text(9_999_999.0) == "9999999.0")
    #expect(JavaDecimal.text(-1e7) == "-1.0E7")
    #expect(JavaDecimal.text(Float(1e7)) == "1.0E7")
    #expect(JavaDecimal.text(Float(1e7).nextDown) == "9999999.0")
    #expect(JavaDecimal.text(Float(0.001)) == "0.001")
    #expect(JavaDecimal.text(Float(0.001).nextDown) == "9.999999E-4")
  }

  @Test func aValueWrittenOutHasADigitAfterThePoint() {
    #expect(JavaDecimal.text(1.0) == "1.0")
    #expect(JavaDecimal.text(-1.5) == "-1.5")
    #expect(JavaDecimal.text(100.0) == "100.0")
    #expect(JavaDecimal.text(123.25) == "123.25")
    #expect(JavaDecimal.text(0.30000000000000004) == "0.30000000000000004")
    #expect(JavaDecimal.text(0.05) == "0.05")
  }

  @Test func eNotationHasADigitAfterThePoint() {
    #expect(JavaDecimal.text(1e-5) == "1.0E-5")
    #expect(JavaDecimal.text(1.25e-5) == "1.25E-5")
    #expect(JavaDecimal.text(1e23) == "1.0E23")
    #expect(JavaDecimal.text(1.2345678e7) == "1.2345678E7")
    #expect(JavaDecimal.text(Double.greatestFiniteMagnitude) == "1.7976931348623157E308")
    #expect(JavaDecimal.text(Float.greatestFiniteMagnitude) == "3.4028235E38")
  }

  /// Where the fewest digits are one, the nearest decimal of one or two is taken: so the least
  /// double is 4.9E-324, not 5.0E-324, and the double nearest 1e-322 is 9.9E-323.
  @Test func whereOneDigitWouldDoTheNearestOfTwoIsTaken() {
    #expect(JavaDecimal.text(Double.leastNonzeroMagnitude) == "4.9E-324")
    #expect(JavaDecimal.text(-Double.leastNonzeroMagnitude) == "-4.9E-324")
    #expect(JavaDecimal.text(Double(bitPattern: 2)) == "9.9E-324")
    #expect(JavaDecimal.text(Double(bitPattern: 3)) == "1.5E-323")
    #expect(JavaDecimal.text(Double(bitPattern: 0x12)) == "8.9E-323")
    #expect(JavaDecimal.text(Double(bitPattern: 0x14)) == "9.9E-323")
    #expect(JavaDecimal.text(Double(bitPattern: 0x15)) == "1.04E-322")
    #expect(JavaDecimal.text(Double(bitPattern: 0x51)) == "4.0E-322")
    #expect(JavaDecimal.text(Float.leastNonzeroMagnitude) == "1.4E-45")
    #expect(JavaDecimal.text(Float(bitPattern: 2)) == "2.8E-45")
    #expect(JavaDecimal.text(Float(bitPattern: 6)) == "8.4E-45")
    #expect(JavaDecimal.text(Float(bitPattern: 7)) == "9.8E-45")
    #expect(JavaDecimal.text(Float(bitPattern: 8)) == "1.1E-44")
  }

  /// A value whose fewest digits are one, and which is that decimal or within a rounding of it,
  /// keeps it: the nearest of two digits is the same decimal.
  @Test func aOneDigitValueKeepsItsDigit() {
    #expect(JavaDecimal.text(2.0) == "2.0")
    #expect(JavaDecimal.text(9.0) == "9.0")
    #expect(JavaDecimal.text(0.5) == "0.5")
    #expect(JavaDecimal.text(1e-300) == "1.0E-300")
    #expect(JavaDecimal.text(9e-300) == "9.0E-300")
    #expect(JavaDecimal.text(1e300) == "1.0E300")
    #expect(JavaDecimal.text(1e-5 as Float) == "1.0E-5")
    #expect(JavaDecimal.text(Float(1e10)) == "1.0E10")
  }

  /// On a tie between two decimals of the fewest digits, the even one.
  @Test func aTieTakesTheEvenDigit() {
    #expect(JavaDecimal.text(Float(bitPattern: 0x3980_0000)) == "2.4414062E-4")
    #expect(JavaDecimal.text(Float(bitPattern: 0x00800000)) == "1.1754944E-38")
  }

  @Test func aDescriptionIsReadAsItsDecimal() {
    #expect(JavaDecimal(description: "1e-05") == JavaDecimal(1, times10ToThe: -5))
    #expect(JavaDecimal(description: "0.0001") == JavaDecimal(1, times10ToThe: -4))
    #expect(JavaDecimal(description: "10000000.0") == JavaDecimal(1, times10ToThe: 7))
    #expect(JavaDecimal(description: "2.5e+16") == JavaDecimal(25, times10ToThe: 15))
    #expect(JavaDecimal(description: "120") == JavaDecimal(12, times10ToThe: 1))
  }

  /// Swift never writes such a description, but a part that isn't a number reads as 0.
  @Test func aMalformedDescriptionsPartReadsAsZero() {
    #expect(JavaDecimal(description: "3ex") == JavaDecimal(3, times10ToThe: 0))
    #expect(JavaDecimal(description: "x.5") == JavaDecimal(0, times10ToThe: -1))
    #expect(JavaDecimal(description: "x") == JavaDecimal(0, times10ToThe: 0))
  }

  @Test func aDecimalsTrailingZerosMoveIntoItsExponent() {
    let decimal = JavaDecimal(1200, times10ToThe: -5)
    #expect(decimal.significand == 12)
    #expect(decimal.exponent == -3)
    #expect(JavaDecimal(0, times10ToThe: 3).significand == 0)
  }

  /// A binary value compares with a decimal exactly, however far apart their powers.
  @Test func aValueComparesWithADecimalExactly() {
    let least = Exact(Double.leastNonzeroMagnitude)
    #expect(least.significand == 1)
    #expect(least.exponent == -1074)
    #expect(least.isBelow(495, times10ToThe: -326))
    #expect(!least.isBelow(494, times10ToThe: -326))
    let one = Exact(1.0)
    #expect(one.significand == 1 << 52)
    #expect(one.exponent == -52)
    #expect(!one.isBelow(1, times10ToThe: 0))
    #expect(one.isBelow(10_000_000_000_000_001, times10ToThe: -16))
    let big = Exact(Double.greatestFiniteMagnitude)
    #expect(big.isBelow(17_976_931_348_623_158, times10ToThe: 292))
    #expect(!big.isBelow(17_976_931_348_623_157, times10ToThe: 292))
    #expect(Exact(Float(bitPattern: 1)).exponent == -149)
  }

  @Test func naturalsCompareByTheirTopDigits() {
    var big = Natural(1)
    big.multiply(by: 2, times: 64)
    #expect(big.digits == [0, 0, 1])
    #expect(Natural(UInt64.max) < big)
    #expect(!(big < Natural(UInt64.max)))
    #expect(Natural(0x1_0000_0001) < Natural(0x2_0000_0000))
    #expect(Natural(0x1_0000_0001) < Natural(0x1_0000_0002))
    #expect(!(Natural(0x1_0000_0002) < Natural(0x1_0000_0001)))
    #expect(Natural(0x2_0000_0000) > Natural(0x1_FFFF_FFFF))
    #expect(!(Natural(7) < Natural(7)))
    #expect(Natural(0).digits.isEmpty)
    var ten = Natural(1)
    ten.multiply(by: 10, times: 0)
    #expect(ten.digits == [1])
  }
}
