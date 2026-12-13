import Testing

@testable import Proptastic

@Suite struct NumeralsTests {
  let any = "18446744073709551615"

  /// Decision 154: a plain numeral is a whole number as `Int64` draws it, then a point flag, and
  /// one to three digits after it; choice 0 is `"0"`.
  @Test func aPlainNumeralIsAWholeNumberAndPerhapsAFraction() throws {
    #expect(try replayed(numerals(), "") == ("0", "0/0 0/\(any) 0/1"))
    #expect(try replayed(numerals(), "0 2").value == "-1")
    #expect(
      try replayed(numerals(), "0 3 1 2 5 0 9") == ("2.509", "0/0 3/\(any) 1/1 2/2 5/9 0/9 9/9"))
    #expect(try replayed(numerals(), "0 1 1 0 7").value == "1.7")
    #expect(try replayed(numerals(), "0 4 1 0 9").value == "-2.9")
  }

  /// Each edge, in the contract's order, after a set flag: one even choice over the eighteen.
  @Test func theEdgesAreTheContractsInOrder() throws {
    let edges = try (0..<18).map { at in try replayed(numerals(), "1 \(at)").value }
    #expect(
      edges == [
        "-", "+", ".", "1.", ".5", "-0", "00", "1e5", "0x1F", "0X80000000", "1L", "NaN",
        "Infinity", " 1 ", "1_000", "١٢٣", "１", "²",
      ])
    #expect(try replayed(numerals(), "1 99").choices == "1/1 17/17")
    // Most break `Int64`'s own parse: `-0` and `00` it reads, which a stricter parser may not.
    #expect(edges.filter { edge in Int64(edge) != nil } == ["-0", "00"])
  }

  /// At random, about one numeral in 8 is an edge, and about one plain numeral in 4 has a
  /// fraction.
  @Test func atRandomEdgesComeUpOneTryIn8() {
    let drawn = sampled(numerals(), seed: 0x5eed, count: 16_000)
    let edges = drawn.filter(numeralEdges.contains).count
    #expect((1800..<2250).contains(edges), "\(edges)")
    let fractions = drawn.filter { text in text.contains(".") && !numeralEdges.contains(text) }
    #expect((3200..<3800).contains(fractions.count), "\(fractions.count)")
  }
}
