import Testing

@testable import Proptastic

/// A board whose empty cells are nil, as a game's model may hold them.
struct Board: Equatable {
  let width: Int
  let cells: [String?]
  let owner: String?
  let marked: Int??
}

/// A board with its first cell empty when `number` is under 5, and the rest nil at each depth.
private func board(_ number: Int) -> Board {
  Board(width: 1, cells: [number < 5 ? nil : "X", nil], owner: nil, marked: .some(nil))
}

@Suite struct NilPinTests {
  @Test func aNilAtAnyDepthPrintsAndItsPinBuildsTheValueThatFailed() async throws {
    let issues = await reported { reporting in
      await forAll(integers().atLeast(0).atMost(9).map(board)).seed(0x5eed)
        .check(reporting: reporting) { board in #expect(board.cells[0] != nil) }
    }
    let lines = try #require(issues.only).split(separator: "\n").suffix(4)
    #expect(
      Array(lines) == [
        "  shrunk counterexample:",
        "    Board(width: 1, cells: [nil, nil], owner: nil, marked: Optional(nil))",
        "  pin it:",
        "    .example(Board(width: 1, cells: [nil, nil], owner: nil, marked: .some(nil)))",
      ])
    // the pin line above, pasted: it compiles, and builds the board that failed
    #expect(Board(width: 1, cells: [nil, nil], owner: nil, marked: .some(nil)) == board(0))
  }
}
