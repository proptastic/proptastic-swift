import Testing

@testable import Proptastic

/// The draw of a domain whose edges are 5, 7 and 9, drawn as `7 0` to `7 2`, and whose plain path
/// draws any digit `n` as `0 n`: each edge knows its plain choices, and each plain value that is
/// an edge knows the edge's.
func edgesAsValues(_ candidate: [Choice]) -> Typed {
  let drawn = candidate.map(\.value)
  let isEdge = drawn.first == 7
  let value: UInt64 = drawn.count == 2 ? (isEdge ? [5, 7, 9][Int(min(drawn[1], 2))] : drawn[1]) : 0
  let asEdge = [UInt64(5), 7, 9].firstIndex(of: value).map { at in under(9, [7, UInt64(at)]) }
  return Typed(
    choices: candidate, plain: isEdge ? under(9, [0, value]) : nil, asEdges: isEdge ? nil : asEdge)
}

@Suite struct EdgeShrinkTests {
  @Test func anEdgeIsDrawnPlainlyOnceTheOtherPassesAreStuck() async {
    let edge = edged(under(9, [7, 0]), plain: under(9, [0, 9]))
    let fails = { (values: [UInt64]) in values == [7, 0] || values == [0, 9] }
    let shrunk = await shrunkBare(edge, fails)
    #expect(shrunk.choices.choices.map(\.value) == [0, 9] && shrunk.steps == 1)
    let spent = await shrunkBare(edge, budget: 0, fails)
    #expect(spent.choices.choices.map(\.value) == [7, 0])
  }

  @Test func aPlainValueThatIsAnEdgeShrinksAmongTheEdges() async {
    let runs = Ran()
    // 9 fails however it's drawn, 5 only as an edge.
    let test = { (candidate: [Choice]) -> Typed? in
      runs.candidates.append([])
      let drawn = edgesAsValues(candidate)
      let value = drawn.plainChoices.dropFirst().first?.value
      return candidate.count == 2 && (value == 9 || (value == 5 && drawn.edged)) ? drawn : nil
    }
    let start = edgesAsValues(under(9, [0, 9]))
    let shrunk = await shrink(start, test)
    #expect(shrunk.choices.choices.map(\.value) == [7, 0])
    // One step the shrink among the edges kept, and one for taking what it found.
    #expect(shrunk.steps == 2 && runs.candidates.count == 35)
    runs.candidates = []
    let spent = await shrink(start, budget: 1, test)
    #expect(runs.candidates.count == 1 && spent.choices.choices.map(\.value) == [0, 9])
  }

  @Test func edgesThatFindNothingSimplerAreLeft() async {
    let runs = Ran()
    let shrunk = await shrink(edgesAsValues(under(9, [0, 9]))) { candidate in
      runs.candidates.append([])
      return candidate.map(\.value) == [0, 9] ? edgesAsValues(candidate) : nil
    }
    #expect(runs.candidates.count < 100)
    #expect(shrunk.choices.choices.map(\.value) == [0, 9] && shrunk.steps == 0)
    let plainer = await shrink(edgesAsValues(under(9, [0, 9]))) { candidate in
      [[0, 9], [7, 2]].contains(candidate.map(\.value)) ? edgesAsValues(candidate) : nil
    }
    #expect(plainer.choices.choices.map(\.value) == [0, 9] && plainer.steps == 0)
  }

  @Test(arguments: 0..<40)
  func aShrinkAmongTheEdgesKeepsToTheBudget(budget: Int) async {
    let runs = Ran()
    _ = await shrink(edgesAsValues(under(9, [0, 9])), budget: budget) { candidate in
      runs.candidates.append([])
      let drawn = edgesAsValues(candidate)
      let value = drawn.plainChoices.dropFirst().first?.value
      return candidate.count == 2 && (value == 9 || (value == 5 && drawn.edged)) ? drawn : nil
    }
    #expect(runs.candidates.count <= budget)
    #expect(budget < 35 || runs.candidates.count == 35)
  }

  @Test func aShrinkFromTheEdgesDoesntShrinkFromThemAgain() async {
    let edges = Ran()
    _ = await shrink(edgesAsValues(under(9, [0, 9]))) { candidate in
      if candidate.map(\.value) == [7, 2] { edges.candidates.append([]) }
      return [[0, 9], [7, 2]].contains(candidate.map(\.value)) ? edgesAsValues(candidate) : nil
    }
    #expect(edges.candidates.count == 1)
  }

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
}
