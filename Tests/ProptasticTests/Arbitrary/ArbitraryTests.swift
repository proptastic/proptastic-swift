import Testing

@testable import Proptastic

@Suite struct StandardByTypeTests {
  /// The choices `text` replays, through `domain` and through `word`, are the same value and the
  /// same choices.
  func same<D: IntoDomain, W: IntoDomain>(_ domain: D, _ word: W, _ text: String) throws -> Bool
  where D.Value: Equatable, D.Value == W.Value {
    let byType = try replayed(domain, text)
    let byWord = try replayed(word, text)
    return byType.value == byWord.value && byType.choices == byWord.choices
  }

  @Test func eachIntegerIsDrawnAsIntegersDrawsIt() throws {
    #expect(try same(any(Int.self), integers(), "5"))
    #expect(try same(any(Int8.self), integers(Int8.self), "200"))
    #expect(try same(any(Int16.self), integers(Int16.self), "7"))
    #expect(try same(any(Int32.self), integers(Int32.self), "9"))
    #expect(try same(any(Int64.self), integers(Int64.self), "3"))
    #expect(try same(any(Int128.self), integers(Int128.self), "1 2"))
    #expect(try same(any(UInt.self), integers(UInt.self), "4"))
    #expect(try same(any(UInt8.self), integers(UInt8.self), "250"))
    #expect(try same(any(UInt16.self), integers(UInt16.self), "6"))
    #expect(try same(any(UInt32.self), integers(UInt32.self), "8"))
    #expect(try same(any(UInt64.self), integers(UInt64.self), "2"))
    #expect(try same(any(UInt128.self), integers(UInt128.self), "1 2"))
  }

  @Test func floatsDoublesAndBooleansAreDrawnAsTheirWordsDrawThem() throws {
    #expect(try same(any(Double.self), doubles(), "1 5 0 0"))
    #expect(try same(any(Float.self), floats(), "1 5 0 0"))
    #expect(try same(any(Bool.self), booleans(), "1"))
  }

  /// E26: a `Character` is one character as strings draw each, in strings' order, `a` the
  /// simplest, and never a choice more than strings' own.
  @Test func aCharacterIsDrawnAsOneCharacterOfAString() throws {
    #expect(try replayed(any(Character.self), "") == ("a", "0/1112063"))
    #expect(try replayed(any(Character.self), "26") == ("A", "26/1112063"))
    #expect(try same(any(Character.self), CodePoints.all, "1112063"))
    let word = strings().ofLength(1).map { text in text.first ?? "a" }
    #expect(try same(any(Character.self), word, "5"))
    #expect(try replayed(any([Character].self), "1 7 1 0 0").value == ["h", "a"])
  }

  /// A `String` is drawn as `strings()` draws one, so a struct's string field is drawn by its
  /// type too, as Java's `any(String.class)` and Rust's `String` are.
  @Test func aStringIsDrawnAsStringsDrawsIt() throws {
    #expect(try replayed(any(String.self), "") == ("", "0/1"))
    #expect(try same(any(String.self), strings(), "1 7 1 0 0"))
    #expect(try same(any(String.self), strings(), "1 233 1 105 1 64 0"))
    #expect(try replayed(any([String: Bool].self), "1 1 7 0 1 0").value == ["h": true])
  }

  @Test func anOptionalIsNilFirstThenAValue() throws {
    #expect(try replayed(any(UInt8?.self), "") == (nil, "0/1"))
    #expect(try replayed(any(UInt8?.self), "1 7") == (7, "1/1 7/255"))
    #expect(try same(any(Int8?.self), optionals(integers(Int8.self)), "1 9"))
  }

  @Test func anArrayIsDrawnAsAList() throws {
    let text = "1/1 1/1 1/1 0/1 0/1"
    #expect(try replayed(any([Bool].self), text) == ([true, false], text))
    let long = try replayed(
      any([Bool].self), Array(repeating: "1", count: 300).joined(separator: " "))
    #expect(long.value.count == 100)
    #expect(try same(any([Bool].self), lists(booleans()), "1 0 1 1 1 0 0"))
  }

  @Test func aSetIsDrawnAsASetAndDropsAValueDrawnAgain() throws {
    let text = "1 3 1 3 1 4 0"
    #expect(try replayed(any(Set<UInt8>.self), text).value == [3, 4])
    #expect(try same(any(Set<UInt8>.self), sets(integers(UInt8.self)), text))
    let all = (0..<300).map { index in "1 \(index % 256)" }.joined(separator: " ")
    #expect(try replayed(any(Set<UInt8>.self), all).value.count == 100)
  }

  @Test func aDictionaryDrawsEachKeyThenItsValueAndKeepsAKeysFirst() throws {
    let text = "1 3 1 1 3 0 1 4 0 0"
    #expect(try replayed(any([UInt8: Bool].self), text).value == [3: true, 4: false])
    #expect(try same(any([UInt8: Bool].self), maps(integers(UInt8.self), booleans()), text))
    let all = (0..<300).map { index in "1 \(index % 256) 0" }.joined(separator: " ")
    #expect(try replayed(any([UInt8: Bool].self), all).value.count == 100)
  }

  @Test func aCollectionByTypeIsAboutSevenLongOnAverage() {
    let drawn = sampled(any([Bool].self), seed: 5, count: 2000)
    let mean = Double(drawn.map(\.count).reduce(0, +)) / 2000
    #expect((6.0..<8.0).contains(mean))
  }
}

@Suite struct RecordsByTypeTests {
  @Test func aRecordDrawsEachFieldByItsTypeInOrder() throws {
    #expect(try replayed(any(Line.self), "7 1") == (Line(quantity: 7, gift: true), "7/255 1/1"))
    let order = try replayed(any(Ticket.self), "1 7 1 0")
    #expect(order.value == Ticket(lines: [Line(quantity: 7, gift: true)]))
    #expect(order.choices == "1/1 7/255 1/1 0/1")
  }

  @Test func withDrawsAFieldFromItsOwnDomainWhereverItsTypeIs() throws {
    let few = integers(UInt8.self).atLeast(1).atMost(9)
    let lines = any(Line.self).with(\Line.quantity, few)
    #expect(try replayed(lines, "0 1") == (Line(quantity: 1, gift: true), "0/8 1/1"))
    let orders = any(Ticket.self).with(\Line.quantity, few)
    for order in sampled(orders, seed: 3, count: 200) {
      #expect(order.lines.allSatisfy { line in (1...9).contains(line.quantity) })
    }
    #expect(refusal(orders) == nil)
  }

  @Test func aLaterWithForTheSameFieldIsTheOneDrawn() throws {
    let lines = any(Line.self).with(\Line.gift, elements(true)).with(\Line.gift, elements(false))
    #expect(try replayed(lines, "3 1").value == Line(quantity: 3, gift: false))
  }

  @Test func aFieldOfATypeNeverDrawnIsRefused() {
    #expect(
      refusal(any(Line.self).with(\Ticket.lines, lists(any(Line.self))))
        == "proptastic: any(Line.self).with(…) names a field of Ticket that's never drawn, because "
        + "Line holds no Ticket.")
  }

  @Test func aKeyPathThatIsntAFieldDrawnIsRefused() {
    #expect(
      refusal(any(Ticket.self).with(\Line.double, elements(4)))
        == "proptastic: any(Ticket.self).with(…) names a field of Line, of type Int, that Line "
        + "doesn't draw by type.")
  }

  @Test func theFirstRefusalIsKeptAndTheGivenDomainsIsSaid() {
    let empty = integers(UInt8.self).atLeast(2).atMost(1)
    let refused = refusal(any(Line.self).with(\Line.quantity, empty))
    #expect(refused?.contains("has no values, because 2 is above 1") == true)
    let first = any(Line.self).with(\Line.double, elements(4)).with(\Line.quantity, empty)
    #expect(refusal(first)?.contains("of type Int") == true)
  }
}

@Suite struct DeepByTypeTests {
  @Test func anEnumPicksACaseEachAsLikelyTheFirstTheSimplest() throws {
    #expect(try replayed(any(Sum.self), "0 5") == (.number(5), "0/1 5/255"))
    let plus = try replayed(any(Sum.self), "1 0 1 0 2")
    #expect(plus == (.plus(.number(1), .number(2)), "1/1 0/1 1/255 0/1 2/255"))
  }

  /// Four levels in, a sum picks only the case that ends it: a pick of 0 of 0.
  @Test func pastFourLevelsAnEnumPicksOnlyTheCasesThatEndIt() throws {
    let deep = try replayed(any(Sum.self), Array(repeating: "1", count: 40).joined(separator: " "))
    #expect(deep.value.depth == 4)
    #expect(deep.choices.hasPrefix("1/1 1/1 1/1 1/1 0/0 1/255"))
  }

  /// Where every case holds a type being drawn, a draw still picks among them all, and ends where
  /// a part of it can, as a list can be empty.
  @Test func anEnumWithNoCaseThatEndsPicksAmongThemAll() throws {
    let tree = try replayed(any(Tree.self), Array(repeating: "1", count: 12).joined(separator: " "))
    #expect(tree.value.height == 7)
    #expect(tree.choices.hasPrefix("0/0 1/1 0/0 1/1 0/0 1/1"))
    let heights = sampled(any(Tree.self), seed: 2, count: 300).map(\.height)
    #expect(heights.allSatisfy { height in height < 20 })
  }

  /// `levels` ways back into `Sum`, then what `look` says.
  func inside<T>(_ levels: Int, _ look: (ByType) -> T) -> T {
    let byType = ByType(given: [:], from: Source.spanned([]))
    let backs = (0...levels).map { _ in byType.enter(Sum.self) }
    #expect(byType.deep == levels)
    let seen = look(byType)
    for back in backs.reversed() {
      byType.leave(back)
    }
    #expect(byType.deep == 0)
    return seen
  }

  @Test func aCollectionOfATypeBeingDrawnDrawsAQuarterAsManyEachLevel() {
    let more = { (levels: Int) in self.inside(levels) { byType in byType.more(Sum.holds) } }
    let average = { (chance: Double) in chance / (1 - chance) }
    #expect(more(0) == moreChance)
    #expect(abs(average(more(1)) - 1.75) < 1e-9)
    #expect(abs(average(more(2)) - 0.4375) < 1e-9)
    #expect(abs(average(more(3)) - 0.109_375) < 1e-9)
    #expect(more(5) == more(3))
    #expect(inside(2) { byType in byType.more(UInt8.holds) } == moreChance)
  }

  @Test func aTypeBeingDrawnFurtherOutCountsAsMuchAsTheInnermost() {
    let byType = ByType(given: [:], from: Source.spanned([]))
    #expect(!byType.enter(Sum.self))
    #expect(byType.enter(Sum.self))
    #expect(!byType.enter(Plain.self))
    #expect(abs(byType.more(Sum.holds) / (1 - byType.more(Sum.holds)) - 1.75) < 1e-9)
  }

  @Test func anOptionalOfATypeBeingDrawnIsTooDeepFromFourLevels() {
    let tooDeep = { (levels: Int) in self.inside(levels) { byType in byType.tooDeep(Sum.self) } }
    #expect([tooDeep(3), tooDeep(4), tooDeep(5)] == [false, true, true])
    #expect(!inside(4) { byType in byType.tooDeep(UInt8.self) })
    #expect(inside(4) { byType in byType.draw(Sum?.self, from: Source.random(1)) } == nil)
  }

  @Test func aTypeMetAgainIsAWayBackOnlyWhileItsDrawn() {
    let byType = ByType(given: [:], from: Source.spanned([]))
    #expect(!byType.enter(Sum.self))
    #expect(!byType.enter(UInt8.self))
    #expect(byType.enter(Sum.self))
    byType.leave(true)
    byType.leave(false)
    #expect(byType.enter(Sum.self))
    #expect(byType.deep == 1)
    byType.leave(true)
    byType.leave(false)
    #expect(!byType.enter(Sum.self))
  }

  @Test func aCollectionOrAnOptionalHoldsItsElementsTypes() {
    var parts = Parts()
    parts.holds([UInt8: Set<Int8?>].self)
    #expect(parts.reached(UInt8.self) && parts.reached(Set<Int8?>.self))
    #expect(parts.reached(Int8?.self) && parts.reached(Int8.self))
    #expect(!parts.reached(Bool.self) && parts.reached.count == 5)
  }

  @Test func aTypeThatHoldsNothingAddsNothing() throws {
    var parts = Parts()
    parts.holds(Plain.self)
    #expect(parts.reached(Plain.self) && parts.reached.count == 1 && parts.fields.isEmpty)
    #expect(try replayed(any(Plain.self), "").choices == "")
  }
}
