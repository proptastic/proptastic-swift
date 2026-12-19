import Testing

@testable import Proptastic

/// `number` as the counterexample line shows it and as the pin line writes it.
private func forms<Whole: FixedWidthInteger>(_ number: Whole) -> [String] {
  [shown(number).flat, Writer().source(number)?.flat ?? "none"]
}

/// A whole number at its bound by its name, near a power of two in hex, and any other in decimal
/// (decision 188), each rule on the counterexample line and the pin line.
@Suite struct WholeNumbersTests {
  @Test func aNumberAtItsBoundIsNamedByIt() {
    #expect(forms(UInt64.max) == ["UInt64.max", "UInt64.max"])
    #expect(forms(Int32.min) == ["Int32.min", "Int32.min"])
    #expect(forms(Int32.max) == ["Int32.max", "Int32.max"])
    #expect(forms(Int64.max) == ["Int64.max", "Int64.max"])
    #expect(forms(Int.max) == ["Int.max", "Int.max"])
    #expect(forms(Int.min) == ["Int.min", "Int.min"])
    #expect(forms(UInt.max) == ["UInt.max", "UInt.max"])
    #expect(forms(Int128.min) == ["Int128.min", "Int128.min"])
    #expect(forms(UInt128.max) == ["UInt128.max", "UInt128.max"])
  }

  @Test func aNumberUpToNinetyNineFromItsBoundIsNamedByItAndNoFarther() {
    #expect(forms(Int32.max - 1) == ["Int32.max - 1", "Int32.max - 1"])
    #expect(forms(Int64.min + 2) == ["Int64.min + 2", "Int64.min + 2"])
    #expect(forms(UInt32.max - 99) == ["UInt32.max - 99", "UInt32.max - 99"])
    #expect(forms(Int32.min + 99) == ["Int32.min + 99", "Int32.min + 99"])
    #expect(forms(Int32.max - 100) == ["2147483547", "2147483547 as Int32"])
    #expect(forms(Int32.min + 100) == ["-2147483548", "-2147483548 as Int32"])
    #expect(forms(Int.max - 100) == ["9223372036854775707", "9223372036854775707"])
  }

  @Test func aNumberWithinOneOfAPowerOfTwoIsInHexItsDigitsInFours() {
    #expect(forms(UInt64(4_294_967_295)) == ["0xFFFF_FFFF", "0xFFFF_FFFF as UInt64"])
    #expect(forms(UInt64(1) << 32) == ["0x1_0000_0000", "0x1_0000_0000 as UInt64"])
    #expect(forms(UInt64(1) << 31) == ["0x8000_0000", "0x8000_0000 as UInt64"])
    #expect(forms(UInt64(1) << 63) == ["0x8000_0000_0000_0000", "0x8000_0000_0000_0000 as UInt64"])
    #expect(forms(Int64(-2_147_483_649)) == ["-0x8000_0001", "-0x8000_0001 as Int64"])
    #expect(forms(Int64(1) << 62) == ["0x4000_0000_0000_0000", "0x4000_0000_0000_0000 as Int64"])
    #expect(forms((1 << 53) + 1) == ["0x20_0000_0000_0001", "0x20_0000_0000_0001"])
    #expect(forms(1 << 32) == ["0x1_0000_0000", "0x1_0000_0000"])
    #expect(forms(Int32(131_071)) == ["0x1_FFFF", "0x1_FFFF as Int32"])
    #expect(
      forms(UInt128(1) << 100) == [
        "0x10_0000_0000_0000_0000_0000_0000", "0x10_0000_0000_0000_0000_0000_0000 as UInt128",
      ])
  }

  @Test func aNumberOfFiveDigitsOrNearNothingIsInDecimal() {
    #expect(forms(UInt32(65_535)) == ["65535", "65535 as UInt32"])
    #expect(forms(65_536) == ["65536", "65536"])
    #expect(forms(99_999) == ["99999", "99999"])
    #expect(forms(-99_999) == ["-99999", "-99999"])
    #expect(forms(100_000) == ["100000", "100000"])
    #expect(forms(Int32(-32_768)) == ["-32768", "-32768 as Int32"])
    #expect(forms(131_070) == ["131070", "131070"])
    #expect(forms(131_074) == ["131074", "131074"])
    #expect(forms(Int64(4_294_967_294)) == ["4294967294", "4294967294 as Int64"])
    #expect(forms(123_456_789) == ["123456789", "123456789"])
  }

  @Test func theNarrowTypesBoundsAreInDecimalAsTheyAreFiveDigitsOrFewer() {
    #expect(forms(UInt8.max) == ["255", "255 as UInt8"])
    #expect(forms(Int8.min) == ["-128", "-128 as Int8"])
    #expect(forms(UInt16.max) == ["65535", "65535 as UInt16"])
    #expect(forms(Int16.min) == ["-32768", "-32768 as Int16"])
    #expect(forms(UInt64.min) == ["0", "0 as UInt64"])
  }

  @Test func theRuleHoldsInsideWhatHoldsTheNumber() {
    let held: (Int32, [UInt64]) = (Int32.max, [5, UInt64(1) << 32])
    #expect(shown(held).flat == "(Int32.max, [5, 0x1_0000_0000])")
    #expect(Writer().source(held)?.flat == "(Int32.max, [5 as UInt64, 0x1_0000_0000 as UInt64])")
    #expect(shown(Optional(Int.min + 1) as Any).flat == "Optional(Int.min + 1)")
    #expect(Writer().source(Optional(Int.min + 1) as Any)?.flat == "Optional(Int.min + 1)")
  }

  @Test func rawShowsEveryWholeNumberInDecimalAtAnyDepth() {
    let held: (Int32, [UInt64]) = (Int32.max, [5, UInt64(1) << 32])
    #expect(shown(held, raw: true).flat == "(2147483647, [5, 4294967296])")
    #expect(
      shown(Optional(Int.min + 1) as Any, raw: true).flat == "Optional(-9223372036854775807)")
    #expect(shown(["a": UInt32.max], raw: true).flat == #"["a": 4294967295]"#)
    #expect(
      shown(Order(held: Int.max, note: "a"), raw: true).flat
        == #"Order(held: 9223372036854775807, note: "a")"#)
  }

  @Test func aSetKeepsItsOrderByTheNumbersThemselves() {
    let numbers: Set<UInt64> = [UInt64.max, 5, UInt64(1) << 32]
    #expect(shown(numbers).flat == "Set([5, 0x1_0000_0000, UInt64.max])")
    #expect(shown(numbers, raw: true).flat == "Set([5, 4294967296, 18446744073709551615])")
  }
}
