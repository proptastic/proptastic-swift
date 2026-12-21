import Testing

@testable import Proptastic

/// A replay with parts drawn afresh: each part's choices drawn in place of the ones it had, and
/// the replay going on after them however many the part took (decision 192).
@Suite struct HolesTests {
  /// What `choices` draw as an array of digits, each part at `holes` drawn afresh, and the choices
  /// drawn.
  private func drawn(_ text: String, _ holes: [Hole]) throws -> ([UInt32], String) {
    let source = Source.holed(try Choices(parsing: text).choices, holes)
    let digits = source.draw(lists(integers(UInt32.self).atMost(9)), in: .draw)
    return (digits, source.choices.text)
  }

  /// The element of a digits' array whose flag is at `from`, `to` past its digit.
  private func element(_ from: Int, seed: UInt64? = nil) -> Hole {
    Hole(from: from, to: from + 2, label: .element, depth: 2, seed: seed)
  }

  @Test func aPartWithNoSeedIsDrawnAsItsSimplest() throws {
    let (digits, choices) = try drawn("1/1 7/9 1/1 8/9 0/1", [element(2)])
    #expect(digits == [7, 0])
    #expect(choices == "1/1 7/9 1/1 0/9 0/1")
  }

  @Test func aPartWithASeedIsDrawnAfreshAndTheReplayGoesOnAfterIt() throws {
    let (digits, _) = try drawn("1/1 7/9 1/1 8/9 1/1 5/9 0/1", [element(2, seed: 3)])
    #expect(digits.count == 3)
    #expect(digits.first == 7)
    #expect(digits.last == 5)
  }

  @Test func aWholeDrawDrawnAfreshTakesAsManyChoicesAsItNeeds() throws {
    let source = Source.holed(
      try Choices(parsing: "1/1 7/9 0/1 4/9").choices,
      [Hole(from: 0, to: 3, label: .draw, depth: 0, seed: nil)])
    let digits = source.draw(lists(integers(UInt32.self).atMost(9)), in: .draw)
    let digit = source.draw(integers(UInt32.self).atMost(9), in: .draw)
    #expect(digits == [])
    #expect(digit == 4)
    #expect(source.choices.text == "0/1 4/9")
  }

  @Test func aHoleOpensOnlyAtItsPlaceLabelAndDepth() throws {
    let text = "1/1 7/9 1/1 8/9 0/1"
    #expect(try drawn(text, [element(1)]).0 == [7, 8])
    #expect(try drawn(text, [Hole(from: 2, to: 4, label: .field, depth: 2)]).0 == [7, 8])
    #expect(try drawn(text, [Hole(from: 2, to: 4, label: .element, depth: 1)]).0 == [7, 8])
    // A hole inside one drawn afresh isn't opened again.
    let whole = Hole(from: 0, to: 5, label: .draw, depth: 0, seed: nil)
    #expect(try drawn(text, [whole, element(2, seed: 3)]).0 == [])
    // Nor inside one drawn as its simplest, where its first element has no flag to stop it.
    let least = Source.holed(
      try Choices(parsing: "7/9 1/1 8/9 0/1").choices,
      [
        Hole(from: 0, to: 4, label: .draw, depth: 0),
        Hole(from: 0, to: 1, label: .element, depth: 2, seed: 3),
      ])
    #expect(least.draw(lists(integers(UInt32.self).atMost(9)).ofSize(atLeast: 1), in: .draw) == [0])
    // A source that keeps no spans opens none.
    let plain = Source.replay(try Choices(parsing: text))
    plain.holes = [element(2)]
    #expect(plain.draw(lists(integers(UInt32.self).atMost(9))) == [7, 8])
  }
}
