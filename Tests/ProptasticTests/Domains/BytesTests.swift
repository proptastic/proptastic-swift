import Foundation
import Testing

@testable import Proptastic

@Suite struct BytesTests {
  /// Whether `bytes` are more than two, each `value`.
  func longAndAll(_ bytes: [UInt8], _ value: UInt8) -> Bool {
    bytes.count > 2 && bytes.allSatisfy { byte in byte == value }
  }

  @Test func aByteStringIsNoEdgeThenAFlagBeforeEachByteThenAZero() throws {
    let text = "0/0 1/1 0/255 1/1 255/255 0/1"
    #expect(try replayed(bytes(), text) == ([0x00, 0xff], text))
    #expect(try replayed(bytes(), "") == ([], "0/0 0/1"))
  }

  @Test func itsLeastBytesTakeNoFlagAndItsMostEndsIt() throws {
    let sized = bytes().ofSize(atLeast: 2, atMost: 3)
    #expect(try replayed(sized, "0 7 9 0") == ([7, 9], "0/0 7/255 9/255 0/1"))
    #expect(try replayed(sized, "0 1 2 1 4 1 4") == ([1, 2, 4], "0/0 1/255 2/255 1/1 4/255"))
    #expect(try replayed(bytes().nonEmpty(), "").value == [0])
    #expect(try replayed(bytes().ofSize(2), "0 1 2 3").value == [1, 2])
  }

  @Test func anEdgeIsEmptyAllZeroOrAll0xff() throws {
    #expect(try replayed(bytes(), "1 0") == ([], "1/1 0/8"))
    #expect(try replayed(bytes(), "1 1 1 1 0") == ([0, 0], "1/1 1/8 1/1 1/1 0/1"))
    #expect(try replayed(bytes(), "1 2 1 1 1 0").value == [0xff, 0xff, 0xff])
    let sized = bytes().ofSize(atLeast: 2, atMost: 3)
    #expect(try replayed(sized, "1 0").value == [0, 0])
    #expect(try replayed(sized, "1 2 1 1") == ([0xff, 0xff, 0xff], "1/1 2/6 1/1"))
  }

  /// Decision 148: after those three, the invalid UTF-8 a decoder must refuse, in the contract's
  /// order, each where the size bounds allow its length, and each refused by a UTF-8 decoder but
  /// the byte-order mark.
  @Test func anEdgeIsAlsoInvalidUTF8WhereTheSizeAllowsIt() throws {
    let fixed = try (3..<9).map { kind in try replayed(bytes(), "1 \(kind)").value }
    #expect(
      fixed == [
        [0xC0, 0xAF], [0xED, 0xA0, 0x80], [0xE2, 0x82], [0x80], [0xEF, 0xBB, 0xBF],
        [0xF4, 0x90, 0x80, 0x80],
      ])
    #expect(fixed.filter { edge in String(validating: edge, as: UTF8.self) == nil }.count == 5)
    #expect(try replayed(bytes(), "1 8").choices == "1/1 8/8")
    #expect(try replayed(bytes().ofSize(3), "1 3") == ([0xED, 0xA0, 0x80], "1/1 3/4"))
    #expect(try replayed(bytes().ofSize(3), "1 4").value == [0xEF, 0xBB, 0xBF])
    #expect(try replayed(bytes().ofSize(atLeast: 5), "1 9").choices == "1/1 2/2 0/1")
  }

  @Test func atRandomBytesKeepTheirSizeAndComeUpAtEachEdge() {
    let drawn = sampled(bytes().ofSize(atMost: 16), seed: 0x5eed, count: 2000)
    #expect(drawn.allSatisfy { each in each.count <= 16 })
    #expect(drawn.contains { each in each.isEmpty })
    #expect(drawn.contains { each in longAndAll(each, 0xff) })
    #expect(drawn.contains { each in longAndAll(each, 0) })
    let edges = (UInt64(0)..<4000).filter { seed in
      let source = Source.random(seed)
      _ = source.draw(bytes())
      return source.choices.choices[0].value == 1
    }
    #expect((0.11..<0.14).contains(Double(edges.count) / 4000))
  }

  @Test func bytesSayTheirSizesRefusal() {
    #expect(refusal(bytes().ofSize(-1)) != nil)
    #expect(refusal(bytes()) == nil)
  }
}

@Suite struct EdgeChoiceTests {
  /// An edge's choice is kept with itself as its bound, and comes up with its chance.
  @Test func anEdgeIsKeptWithItselfAsItsBound() throws {
    let source = Source.replay(try Choices(parsing: "1 0 5"))
    #expect(source.edge(0.5))
    #expect(!source.edge(0.5))
    #expect(source.edge(0.5))
    #expect(source.choices.text == "1/1 0/0 1/1")
    let random = Source.random(4)
    let edges = (0..<4000).filter { _ in random.edge(1.0 / 8) }.count
    #expect((400..<600).contains(edges))
  }

  /// An edge comes up only below its chance: a unit exactly at it is no edge.
  @Test func aUnitAtTheChanceIsNoEdge() {
    var unit = SplitMix64(seed: 13)
    let chance = unit.unit()
    #expect(!Source.random(13).edge(chance))
    #expect(Source.random(13).edge(chance.nextUp))
  }
}

@Suite struct EdgesTests {
  @Test func edgesDrawTheDomainSevenPicksInEightThenAValue() throws {
    let years = integers(Int32.self).atLeast(1).atMost(3000).edges(1900, 2000, 2100)
    #expect(try replayed(years, "6 4") == (5, "6/7 4/2999"))
    #expect(try replayed(years, "7 2") == (2100, "7/7 2/2"))
    let edges = sampled(years, seed: 9, count: 4000).filter { year in
      [1900, 2000, 2100].contains(year)
    }
    #expect((400..<620).contains(edges.count))
  }

  @Test func edgesSayTheirDomainsRefusal() {
    #expect(refusal(integers().atLeast(1).atMost(0).edges(5)) != nil)
    #expect(refusal(integers().edges(5)) == nil)
  }
}

@Suite struct ExcludingTests {
  /// What each golden's choices draw from `domain`, as Java's edition printed them.
  func draws<D: Domain>(_ domain: D, _ goldens: [(String, String)]) throws {
    for (choices, wanted) in goldens {
      let text = choices.replacingOccurrences(of: "max", with: "\(UInt64.max)")
      #expect("\(try replayed(domain, text).value)" == wanted, "\(choices)")
    }
  }

  /// What Java's `Whole.without` and `Elements.without` draw from each text's choices, printed by
  /// Java's edition: the values left out are stepped over by their index.
  @Test func aValueLeftOutIsSteppedOverAsJavasEditionDoes() throws {
    try draws(
      integers(Int32.self).excluding(0),
      [("", "1"), ("1", "-1"), ("2", "2"), ("3", "-2"), ("max", "-2147483648")])
    try draws(integers(Int32.self).excluding(0, 1, -1), [("", "2"), ("1", "-2"), ("2", "3")])
    let oneToTen = integers(Int32.self).atLeast(1).atMost(10)
    try draws(oneToTen.excluding(1, 10), [("", "2"), ("1", "3"), ("7", "9"), ("max", "9")])
    let fromMinusThree = integers(Int32.self).atLeast(-3).atMost(10)
    try draws(
      fromMinusThree.excluding(-3),
      [("", "0"), ("5", "3"), ("6", "4"), ("7", "5"), ("max", "10")])
    try draws(
      fromMinusThree.excluding(-3, -2),
      [("", "0"), ("4", "3"), ("5", "4"), ("6", "5"), ("max", "10")])
    try draws(
      elements("buy", "sell", "hold", "sell").excluding("sell"),
      [("", "buy"), ("1", "hold"), ("2", "hold")])
    #expect(try replayed(oneToTen.excluding(1, 10), "").choices == "0/7")
  }

  @Test func aValueLeftOutIsNeverDrawnAndAValueOutOfRangeIsNoMatter() throws {
    let drawn = sampled(integers(Int8.self).excluding(0, -128, 127), seed: 0x5eed, count: 5000)
    #expect(!drawn.contains { number in [0, -128, 127].contains(number) })
    #expect(drawn.contains(-127) && drawn.contains(126))
    let small = Set(sampled(integers(UInt8.self).atMost(3).excluding(2, 200), seed: 1, count: 500))
    #expect(small == [0, 1, 3])
    let words = Set(sampled(elements("a", "b", "c").excluding("b", "z"), seed: 1, count: 200))
    #expect(words == ["a", "c"])
    #expect(
      try replayed(integers(UInt8.self).atMost(3).excluding(1, 1), "\(UInt64.max)") == (3, "2/2"))
    #expect(try replayed(integers(Int32.self).excluding(0).excluding(1), "").value == -1)
  }

  /// Any other domain rejects a value left out, as a filter does.
  @Test func anyOtherDomainRejectsAValueLeftOut() throws {
    let rest = booleans().excluding(false)
    #expect(try replayed(rest, "0 0 1") == (true, "0/1 0/1 1/1"))
    let source = Source.random(1)
    _ = source.draw(booleans().map { flag in flag }.excluding(true, false))
    #expect(source.rejected == "`.excluding(…)`")
    #expect(refusal(integers().atLeast(1).atMost(0).map { $0 }.excluding(3)) != nil)
    #expect(refusal(booleans().excluding(true)) == nil)
  }
}
