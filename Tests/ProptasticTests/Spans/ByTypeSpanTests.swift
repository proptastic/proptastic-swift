import Testing

@testable import Proptastic

/// What `any(…)` draws is marked as the words that draw the same choices mark it, so a value drawn
/// by type shrinks, and is explained, as one drawn by hand.
@Suite struct ByTypeSpanTests {
  /// The spans of `text` through `domain` are those through `word`.
  func same<D: IntoDomain, W: IntoDomain>(_ domain: D, _ word: W, _ text: String) throws -> Bool {
    try spans(domain, text) == spans(word, text)
  }

  @Test func collectionsAndOptionals() throws {
    let numbers = integers(UInt8.self)
    #expect(try same(any([UInt8].self), lists(numbers), "1 7 1 9 0"))
    #expect(try same(any(Set<UInt8>.self), sets(numbers), "1 7 1 7 1 9 0"))
    #expect(try same(any([UInt8: Bool].self), maps(numbers, booleans()), "1 7 0 1 9 1 0"))
    #expect(try same(any(UInt8?.self), optionals(numbers), "1 7"))
    #expect(try same(any(UInt8?.self), optionals(numbers), "0"))
  }

  @Test func aStructIsARecordOfItsFields() throws {
    let line = domain(integers(UInt8.self), booleans()) { quantity, gift in
      Line(quantity: quantity, gift: gift)
    }
    #expect(try same(any(Line.self), line, "7 1"))
    #expect(try same(any([Line].self), lists(line), "1 7 1 1 9 0 0"))
    #expect(try spans(any(Line.self), "7 1") == "draw[0,2){record[0,2){field[0,1) field[1,2)}}")
  }

  @Test func aFieldGivenItsOwnDomainIsMarkedOnce() throws {
    let given = any(Line.self).with(\Line.quantity, integers(UInt8.self).atMost(9))
    #expect(try spans(given, "7 1") == "draw[0,2){record[0,2){field[0,1) field[1,2)}}")
  }

  /// A case's values are the fields of a record, also where one of them is an enum itself.
  @Test func anEnumIsAVariantWithItsCasesValuesARecord() throws {
    #expect(
      try spans(any(Sum.self), "0 5") == "draw[0,2){variant[0,2){record[1,2){field[1,2)}}}")
    #expect(
      try spans(any(Sum.self), "1 0 1 0 2")
        == "draw[0,5){variant[0,5){record[1,5){"
        + "field[1,3){variant[1,3){record[2,3){field[2,3)}}} "
        + "field[3,5){variant[3,5){record[4,5){field[4,5)}}}}}}")
  }

  @Test func aCaseThatHoldsNothingHasNoRecord() throws {
    #expect(try spans(any(Coin.self), "1") == "draw[0,1){variant[0,1)}")
  }

  /// Each ends its own span, so what's drawn after it isn't inside.
  @Test func whatIsDrawnAfterIsOutside() throws {
    #expect(
      try spans(thenAFlag(any(Line.self)), "7 1 1")
        == "draw[0,3){record[0,2){field[0,1) field[1,2)}}")
    #expect(try spans(thenAFlag(any(Coin.self)), "1 1") == "draw[0,2){variant[0,1)}")
    #expect(
      try spans(thenAFlag(any([UInt8].self)), "1 7 0 1") == "draw[0,4){list[0,3){element[0,2)}}")
    #expect(try spans(thenAFlag(any(UInt8?.self)), "1 7 1") == "draw[0,3){optional[0,2)}")
  }

  /// The sizes a run counts, by the kind of each.
  @Test func collectionsAreCountedAsTheirWordsAre() throws {
    let counted = { (source: Source) in source.measured.drawn.map(\.size) }
    let source = Source.spanned(try Choices(parsing: "1 7 1 9 0").choices)
    _ = source.draw(any([UInt8].self), in: .draw)
    #expect(counted(source) == [2])
  }
}

/// `values`, each with a flag drawn after it.
private func thenAFlag<D: IntoDomain>(_ values: D) -> Made<Bool> {
  domain { source in
    _ = source.draw(values)
    return source.draw(booleans())
  }
}

/// An enum whose cases hold nothing.
private enum Coin: Arbitrary {
  case heads
  case tails

  static func arbitrary(from source: Source, byType: ByType) -> Coin {
    byType.oneOf(
      Coin.self, from: source,
      [
        Variant(holds: { _ in }, draw: { _, _ in .heads }),
        Variant(holds: { _ in }, draw: { _, _ in .tails }),
      ])
  }
}
