import Testing

@testable import Proptastic

@Suite struct FormTests {
  @Test func aByteStringEdgeSaysTheChoicesItsPlainPathDrawsItFrom() {
    let sized = bytes().ofSize(atLeast: 1, atMost: 3)
    #expect(sized.plainChoices(of: [0xFF, 0xFF]) == [0, 255, 1, 255, 0])
    #expect(sized.plainChoices(of: [0xFF, 0xFF, 0xFF]) == [0, 255, 1, 255, 1, 255])
    #expect(sized.plainChoices(of: []) == nil)
    #expect(sized.plainChoices(of: [1, 2, 3, 4]) == nil)
    // An edge, all 0xFF of two: kind 2, then one flag more past the least, then the end's.
    let edge = Source.spanned(under(1, [1]) + under(4, [2]) + under(1, [1, 0]))
    #expect(edge.draw(sized, in: .draw) == [0xFF, 0xFF])
    #expect(edge.typed.plain?.map(\.value) == [0, 255, 1, 255, 0])
  }

  @Test func anEdgeSaysItsPlainFormAndAPlainEdgeItsEdgeForm() {
    let digits = integers(UInt32.self).atMost(9).edges(5)
    // The edge part, then edge 0: 5, drawn plainly as the part's 0 then 5.
    let edge = Source.spanned(under(7, [7, 0]))
    #expect(edge.draw(digits, in: .draw) == 5)
    #expect(edge.typed.plain?.map(\.value) == [0, 5] && edge.typed.asEdges == nil)
    // The plain part, then 5: an edge's value, drawn as the edge part's 7 then 0.
    let plain = Source.spanned(under(7, [0]) + under(9, [5]))
    #expect(plain.draw(digits, in: .draw) == 5)
    #expect(plain.typed.asEdges?.map(\.value) == [7, 0] && plain.typed.plain == nil)
  }

  @Test func edgesOfValuesThatCantBeToldApartAreDrawnAsBefore() {
    struct Box { let number: Int32 }
    let boxes = integers(Int32.self).atLeast(0).atMost(9).map(Box.init).edges(Box(number: 100))
    let drawn = sampled(boxes, seed: 1, count: 200).map(\.number)
    #expect(drawn.contains(100) && drawn.contains { $0 < 10 })
  }
}
