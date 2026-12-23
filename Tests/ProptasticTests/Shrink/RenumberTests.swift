import Testing

@testable import Proptastic

/// Numbers made their ranks (decision 203).
@Suite struct RenumberTests {
  /// `choices` with odd and even ranked apart, then together.
  private func both(_ choices: String) throws -> [String] {
    let read = try Choices(parsing: choices).choices
    return [2, 1].map { parities in Choices(ranked(read, parities: parities)).text }
  }

  @Test func oddAndEvenAreRankedApartThenTogether() throws {
    // 3 and -2, then 50 and -50: each keeps its sign, and its place among those of its sign.
    let signs = try both("5/255 4/255 99/255 100/255")
    #expect(signs == ["1/255 2/255 3/255 4/255", "2/255 1/255 3/255 4/255"])
    let more = try both("9/255 7/255 200/255")
    #expect(more == ["3/255 1/255 2/255", "2/255 1/255 3/255"])
  }

  @Test func equalNumbersStayEqualAnd0Stays0() throws {
    let equal = try both("8/255 0/255 8/255 0/255 6/255")
    #expect(equal == ["4/255 0/255 4/255 0/255 2/255", "2/255 0/255 2/255 0/255 1/255"])
  }

  @Test func eachBoundIsRankedAloneAndFlagsAreLeft() throws {
    let bounds = try both("1/1 9/255 1/1 9/99 7/99")
    #expect(bounds == ["1/1 1/255 1/1 3/99 1/99", "1/1 1/255 1/1 2/99 1/99"])
  }

  @Test func ranksCanChangeNothing() throws {
    let least = "1/255 3/255 2/255"
    #expect(try both(least) == [least, least])
    #expect(try both("0/255 1/1") == ["0/255 1/1", "0/255 1/1"])
  }
}
