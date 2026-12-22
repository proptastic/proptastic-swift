import Testing

@testable import Proptastic

/// `Order(id: 1, quantity: 15, note: "")`, its quantity `quantity`.
private func order(_ quantity: String) -> Spelled {
  .items(
    open: "Order(",
    items: [
      .field(prefix: "id: ", value: .text("1")),
      .field(prefix: "quantity: ", value: .text(quantity)),
      .field(prefix: "note: ", value: .text(#""""#)),
    ], close: ")")
}

/// An array of `items`.
private func bracketed(_ items: [Spelled]) -> Spelled {
  .items(open: "[", items: items, close: "]")
}

/// Where a part drawn afresh showed up in a value as the failure shows it, and the value with the
/// parts that didn't matter left out (decision 192).
@Suite struct ElidedTests {
  @Test func aDifferenceIsFoundAtTheInnermostPartThatHoldsIt() {
    let three = bracketed([.text("0"), .text("1"), .text("2")])
    #expect(three.differs(three) == nil)
    #expect(three.differs(bracketed([.text("0"), .text("9"), .text("2")])) == [1])
    #expect(three.differs(bracketed([.text("9"), .text("9"), .text("2")])) == [])
    #expect(three.differs(bracketed([.text("0"), .text("1"), .text("2"), .text("3")])) == [])
    #expect(
      three.differs(.items(open: "(", items: [.text("0"), .text("1"), .text("2")], close: ")"))
        == [])
    #expect(
      three.differs(.items(open: "[", items: [.text("0"), .text("1"), .text("2")], close: "])"))
        == [])
    #expect(
      three.differs(.items(open: "Set([", items: [.text("0"), .text("1"), .text("2")], close: "]"))
        == [])
    #expect(three.differs(.text("0")) == [])
    // A field's value is its only item, so the way goes through it.
    #expect(order("15").differs(order("16")) == [1, 0])
    let renamed = Spelled.field(prefix: "count: ", value: .text("15"))
    #expect(Spelled.field(prefix: "quantity: ", value: .text("15")).differs(renamed) == [])
  }

  @Test func onlyAnItemInBracketsOrAFieldInThemCanBeLeftOut() {
    let nested = bracketed([.text("0"), order("15")])
    #expect(nested.elidable([0]) == [0])
    #expect(nested.elidable([1, 1]) == [1, 1])
    // A field's value is left out as its field.
    #expect(nested.elidable([1, 1, 0]) == [1, 1])
    #expect(nested.elidable([]) == nil)
    #expect(nested.elidable([2]) == nil)
    #expect(nested.elidable([0, 0]) == nil)
    // A field not in brackets isn't an item.
    #expect(Spelled.field(prefix: "a: ", value: .text("1")).elidable([0]) == nil)
    #expect(nested.part([1, 1, 0]) == .text("15"))
    #expect(nested.part([1, 1, 1]) == nil)
    #expect(nested.part([0, 0]) == nil)
  }

  @Test func aSetsElementsAndADictionarysEntriesAreNeverLeftOut() {
    let set = Spelled.items(open: "Set([", items: [.text("0"), .text("1")], close: "])")
    #expect(set.elidable([1]) == nil)
    let entry = Spelled.field(prefix: #""a": "#, value: .text("1"))
    let dictionary = bracketed([entry])
    #expect(dictionary.elidable([0]) == nil)
    #expect(dictionary.elidable([0, 0]) == nil)
    #expect(bracketed([bracketed([.text("1")])]).elidable([0, 0]) == [0, 0])
  }

  @Test func partsLeftOutReadAsAPattern() {
    let nested = bracketed([.text("0"), order("15"), .text("2")])
    #expect(nested.elided([]) == nested)
    #expect(
      nested.elided([[0], [1, 0], [1, 2]]).flat == #"[_, Order(id: _, quantity: 15, note: _), 2]"#)
    #expect(nested.elided([[2]]).flat == #"[0, Order(id: 1, quantity: 15, note: ""), _]"#)
    let held = Spelled.field(prefix: "order: ", value: order("15"))
    #expect(held.elided([[0, 1]]).flat == #"order: Order(id: 1, quantity: _, note: "")"#)
    #expect(Spelled.text("7").elided([[0]]).flat == "7")
    // A way into one item leaves the others' same places as they are.
    let (one, two) = (bracketed([.text("1"), .text("2")]), bracketed([.text("3"), .text("4")]))
    let pairs = bracketed([one, two])
    #expect(pairs.elided([[0, 1]]).flat == "[[1, _], [3, 4]]")
  }
}
