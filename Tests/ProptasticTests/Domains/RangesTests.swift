import Testing

@testable import Proptastic

@Suite struct RangesTests {
  /// A range keeps its Swift meaning as a sequence: `map` and `filter` are still the standard
  /// library's, not a domain's.
  @Test func aRangeIsStillASequence() {
    let doubled = (1...6).map { number in number * 2 }
    #expect(doubled == [2, 4, 6, 8, 10, 12])
    #expect((0..<10).filter { number in number % 2 == 0 }.count == 5)
  }

  @Test func aRangeOfIntegersIsTheirDomainBoundedByIt() throws {
    #expect(try replayed(1...100, "99") == (100, "99/99"))
    #expect(try replayed(0..<10, "9") == (9, "9/9"))
    #expect(try replayed((Int8.max...), "0").value == .max)
    #expect(try replayed(...UInt8.min, "0").value == 0)
    #expect(try replayed(..<(1 as UInt8), "0").value == 0)
    #expect(try replayed((-3 as Int64)...3, "6").value == -3)
    #expect(try replayed((1 as UInt128)...3, "2").value == 3)
  }

  @Test func everyIntegerTypesRangeIsADomain() throws {
    #expect(try replayed((1 as Int16)...2, "1").value == 2)
    #expect(try replayed((1 as Int32)...2, "1").value == 2)
    #expect(try replayed((1 as Int128)...2, "1").value == 2)
    #expect(try replayed((1 as UInt)...2, "1").value == 2)
    #expect(try replayed((1 as UInt16)...2, "1").value == 2)
    #expect(try replayed((1 as UInt32)...2, "1").value == 2)
    #expect(try replayed((1 as UInt64)...2, "1").value == 2)
  }

  @Test func aRangeOfNumbersIsDoublesOrFloatsBoundedByIt() throws {
    let half = fractionUnit / 2
    #expect(try replayed(1.0...3.0, "2 \(half)").value == 2)
    #expect(try replayed((0 as Float)..<1, "2 \(fractionUnit)").value == (1 as Float).nextDown)
    #expect(try replayed(...(0.0), "2 \(fractionUnit)").value == 0)
    #expect(try replayed((0.5...), "1 0 0").value == 1)
    #expect(try replayed(..<(1.0), "2 \(fractionUnit)").value == (1.0).nextDown)
  }

  @Test func aRangeGoesWhereADomainGoes() throws {
    #expect(try replayed(lists(1...3 as ClosedRange<UInt8>), "1 2 0").value == [3])
    #expect(try replayed(sets(1...3 as ClosedRange<UInt8>), "1 2 0").value == [3])
    #expect(
      try replayed(maps(0..<2 as Range<UInt8>, 5...6 as ClosedRange<UInt8>), "1 1 1 0").value == [
        1: 6
      ])
    #expect(try replayed(optionals(1...3), "1 1").value == 2)
    #expect(try replayed(oneOf(0...0, 10...12), "1 2").value == 12)
    #expect(try replayed(weighted(2, 1...3), "1").value == 2)
    #expect(
      try replayed(integers(UInt8.self).atMost(9).flatMap { most in 0...most }, "4 4").value == 4)
    #expect(try replayed(domain(1...3, 10...12) { low, high in low + high }, "1 1").value == 13)
  }

  @Test func aPropertyDrawsFromRanges() async {
    let seen = Seen()
    let rolls = forAll(1...6, 0.0..<1.0).tries(20).allow("nondeterministic", "it counts its tries")
    let issues = await reported { reporting in
      await rolls.check(reporting: reporting) { die, unit in
        #expect((1...6).contains(die) && (0..<1).contains(unit))
        seen.add("\(die)")
      }
    }
    #expect(issues.isEmpty)
    #expect(seen.all.count == 20)
  }

  /// A range that holds nothing is refused as written, with the range to write in its place.
  @Test func anEmptyRangeIsRefusedAsWritten() {
    #expect(
      refusal(3..<3) == """
        proptastic: 3..<3 has no values, because it stops before 3, where it starts.
        Take its end in:
          3...3
        """)
    #expect(
      refusal(..<(0 as UInt8)) == """
        proptastic: ..<0 has no values, because no UInt8 is below 0.
        Take its end in:
          ...0
        """)
    #expect(refusal(..<Int.min)?.contains("no Int is below -9223372036854775808") == true)
    #expect(refusal(1...1) == nil)
  }

  /// A range of numbers that holds nothing is refused as written too.
  @Test func anEmptyRangeOfNumbersIsRefusedAsWritten() {
    #expect(
      refusal((1.5 as Float)..<1.5)?.hasPrefix(
        "proptastic: 1.5..<1.5 has no values, because it stops before 1.5, where it starts.")
        == true)
    #expect(
      refusal(..<(-Double.greatestFiniteMagnitude))?.hasSuffix(
        "Take its end in:\n  ...-1.7976931348623157e+308") == true)
    #expect(
      refusal((Double.infinity...))
        == "proptastic: inf... has no values, because no Double is between its bounds.")
    #expect(
      refusal(..<(-Double.infinity))
        == "proptastic: ..<-inf has no values, because no Double is between its bounds.")
    #expect(refusal((0.5...)) == nil)
  }

  /// A size takes a range with its Swift meaning, and refuses one that holds none as written.
  @Test func aSizeTakesARange() {
    let lists = Proptastic.lists(booleans())
    #expect(range(lists.ofSize(1...50)) == 1...50)
    #expect(range(lists.ofSize(0..<50)) == 0...49)
    #expect(range(lists.ofSize(2...)) == 2...100)
    #expect(range(lists.ofSize(..<8)) == 0...7)
    #expect(range(lists.ofSize(...8)) == 0...8)
    #expect(
      refusal(lists.ofSize(0..<0)) == """
        proptastic: ofSize(0..<0) has no sizes, because it stops before 0, where it starts.
        Take its end in:
          ofSize(0...0)
        """)
    #expect(
      refusal(lists.ofSize(..<0)) == """
        proptastic: ofSize(..<0) has no sizes, because no size is below 0.
        Take its end in:
          ofSize(...0)
        """)
    #expect(refusal(lists.ofSize(3..<3))?.contains("it stops before 3, where it starts") == true)
    #expect(refusal(lists.ofSize(-5...3))?.contains("a size is 0 or more") == true)
    #expect(refusal(lists.ofSize(atMost: -1).ofSize(0..<0))?.contains("a size is 0") == true)
  }

  private func range<D: SizedDomain>(_ domain: D) -> ClosedRange<Int> {
    domain.sizing.least...domain.sizing.most
  }
}
