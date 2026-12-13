import Testing

@testable import Proptastic

/// `count` long numbers, each too wide to sit beside the others on a narrow line.
func numbers(_ count: Int) -> [Spelled] {
  (0..<count).map { offset in .text("\(1_000_000_000_000 + offset)") }
}

/// An array literal of `items`.
func array(_ items: [Spelled]) -> Spelled {
  .items(open: "[", items: items, close: "]")
}

@Suite struct SpelledTests {
  @Test func aValueThatFitsStaysFlat() {
    let order = Spelled.items(
      open: "Order(", items: [.field(prefix: "held: ", value: .text("0"))], close: ")")
    #expect(order.flat == "Order(held: 0)")
    #expect(order.rendered(from: 0, indent: 0, width: 14) == "Order(held: 0)")
    #expect(array([]).flat == "[]")
  }

  @Test func tooWideEachItemTakesALineWithAComma() {
    let numbers = array(numbers(3))
    #expect(
      numbers.rendered(from: 0, indent: 0, width: 16)
        == "[\n    1000000000000,\n    1000000000001,\n    1000000000002,\n]")
    #expect(
      numbers.rendered(from: 4, indent: 4, width: 16)
        == "[\n        1000000000000,\n        1000000000001,\n        1000000000002,\n    ]")
  }

  @Test func bracketsAroundOneBracketedItemStayOnItsLine() {
    let optional = Spelled.items(open: "Optional(", items: [array(numbers(2))], close: ")")
    #expect(
      optional.rendered(from: 0, indent: 0, width: 20)
        == "Optional([\n    1000000000000,\n    1000000000001,\n])")
  }

  @Test func theBracketedItemBreaksFromWhereItStarts() {
    let optional = Spelled.items(
      open: "Optional(", items: [array([.text("1"), .text("2")])], close: ")")
    #expect(optional.rendered(from: 0, indent: 0, width: 12) == "Optional([\n    1,\n    2,\n])")
  }

  @Test func aLiteralAloneNeverBreaks() {
    let long = Spelled.text("\"" + String(repeating: "a", count: 40) + "\"")
    let optional = Spelled.items(open: "Optional(", items: [long], close: ")")
    #expect(optional.rendered(from: 0, indent: 0, width: 20) == optional.flat)
    #expect(long.rendered(from: 0, indent: 0, width: 20) == long.flat)
    #expect(array([]).rendered(from: 10, indent: 0, width: 5) == "[]")
  }

  @Test func oneFieldTooWideBreaksAsAnyItemDoes() {
    let order = Spelled.items(
      open: "Order(", items: [.field(prefix: "held: ", value: .text("1000000000000"))], close: ")")
    #expect(order.rendered(from: 0, indent: 0, width: 20) == "Order(\n    held: 1000000000000,\n)")
  }

  @Test func aFieldBreaksItsValueAfterItsName() {
    let order = Spelled.items(
      open: "Order(",
      items: [
        .field(prefix: "held: ", value: array(numbers(2))),
        .field(prefix: "limit: ", value: .text("1")),
      ], close: ")")
    #expect(
      order.rendered(from: 0, indent: 0, width: 26)
        == "Order(\n    held: [\n        1000000000000,\n        1000000000001,\n    ],\n"
        + "    limit: 1,\n)")
    let entry = Spelled.field(prefix: "held: ", value: array(numbers(2)))
    #expect(
      entry.rendered(from: 0, indent: 0, width: 26)
        == "held: [\n    1000000000000,\n    1000000000001,\n]")
  }

  @Test func aLinesWidthCountsCharactersNotBytes() {
    let wide = array([.text("\"é\""), .text("\"ü\"")])
    #expect(wide.rendered(from: 0, indent: 0, width: 10) == "[\"é\", \"ü\"]")
    #expect(wide.rendered(from: 1, indent: 0, width: 10) == "[\n    \"é\",\n    \"ü\",\n]")
  }
}
