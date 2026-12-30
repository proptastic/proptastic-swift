import Testing

@testable import Proptastic

/// A replay token's text (decision 226), beside the contract's goldens (GoldenContractTests).
@Suite struct TokenTests {
  private static let property = "SortTests.SortTests/keepsSize()"

  /// The token of `choices` as text, drawn for the property.
  private func token(_ choices: String, tzdb: String? = nil) throws -> Token {
    try #require(Token(of: Self.property, try Choices(parsing: choices), tzdb: tzdb))
  }

  /// The check of `choices` as text: a new id's digits.
  private func check(_ choices: String) -> String {
    String(Names.counterexampleID(of: Self.property, choices).dropFirst())
  }

  @Test func itsCheckIsANewIDsAndItsChoicesHaveNoBounds() throws {
    let choices = "1/1 124/255 0/1 0/9 0/9 0/1 7/7"
    let token = try token(choices)
    #expect(token.description == "pt1_\(check(choices))_1_124_z4_7")
    #expect(token.shown == "pt1_\(check(choices))_…")
    #expect(token.count == 7)
  }

  @Test func oneZeroIsWrittenAsItIsAndNoChoicesAsNothing() throws {
    #expect(try token("0/1 1/1 0/1").description == "pt1_\(check("0/1 1/1 0/1"))_0_1_0")
    let none = try token("")
    #expect(none.description == "pt1_\(check(""))")
    #expect(none.shown == none.description)
    #expect(none.choices.choices.isEmpty)
  }

  @Test(arguments: [
    "", "0/1", "0/1 0/1", "3/9 0/1 0/1 0/1 18446744073709551615/18446744073709551615",
  ])
  func aTokenReadIsTheOneWritten(choices: String) throws {
    let written = try token(choices)
    let read = try #require(Token(parsing: written.description))
    #expect(read == written)
    #expect(read.choices.choices.allSatisfy { choice in choice.bound == .max })
    let given = try Choices(parsing: choices)
    #expect(read.choices.choices.map(\.value) == given.choices.map(\.value))
    #expect(read.fits(Self.property, given.choices))
  }

  @Test func aZonesTokenEndsInItsTzdb() throws {
    let made = try token("3/9", tzdb: "2026e")
    #expect(made.description == "pt1_\(check("3/9"))_3_tz2026e")
    let read = try #require(Token(parsing: made.description))
    #expect(read.tzdb == "2026e")
    #expect(read.count == 1)
    #expect(try token("3/9").tzdb == nil)
  }

  @Test func aTzdbATokenCantHoldIsLeftOut() throws {
    for version in ["2026-E", "", "2026e2026e2026e2026e1", "2026é", "/", ":", "`", "{"] {
      #expect(try token("3/9", tzdb: version) == token("3/9"), "\(version)")
    }
    for version in ["2026e2026e2026e2026e", "0", "9", "a", "z"] {
      #expect(try token("3/9", tzdb: version).tzdb == version)
    }
  }

  @Test func aTokenHoldsAMillionChoicesAtMost() {
    let zeros = { (count: Int) in
      Choices(Array(repeating: Choice(value: 0, bound: 1), count: count))
    }
    #expect(Token(of: Self.property, zeros(1_000_000), tzdb: nil)?.count == 1_000_000)
    #expect(Token(of: Self.property, zeros(1_000_001), tzdb: nil) == nil)
    #expect(Token(parsing: "pt1_50f2b393_z1000000")?.count == 1_000_000)
    #expect(Token(parsing: "pt1_50f2b393_1_z999999")?.count == 1_000_000)
    for past in ["z1000001", "z1000000_1", "z99999999999999999999", "1_z18446744073709551615"] {
      #expect(Token(parsing: "pt1_50f2b393_" + past) == nil, "\(past)")
    }
  }

  @Test func aChecksDigitsAreHex() {
    #expect(Token(parsing: "pt1_0099aaff") != nil)
    for check in ["0099aafg", "0099aaf`", "0099aa/f", "0099aa:f", "0099aaf", "0099aafff"] {
      #expect(Token(parsing: "pt1_" + check) == nil, "\(check)")
    }
  }

  @Test func onlyPtDigitsAndAnUnderscoreMeanAToken() {
    for said in ["pt1_", "pt1_50f2b39", "pt2_x", "pt12_", "pt09_"] {
      #expect(Token.looksLike(said), "\(said)")
    }
    for said in ["", "pt", "pt1", "pt_1", "pt1x_", "xpt1_", "1_", "false", "true"] {
      #expect(!Token.looksLike(said), "\(said)")
    }
  }

  @Test func itFitsATryThatStartsWithItsChoicesUnderTheirBounds() throws {
    let token = try token("1/1 124/255")
    let fits = { (property: String, choices: String) in
      token.fits(property, try Choices(parsing: choices).choices)
    }
    #expect(try fits(Self.property, "1/1 124/255"))
    #expect(try fits(Self.property, "1/1 124/255 0/1"))
    #expect(try !fits("another", "1/1 124/255"))
    #expect(try !fits(Self.property, "1/1 124/254"))
    #expect(try !fits(Self.property, "1/1 123/255"))
    #expect(try !fits(Self.property, "1/1"))
    let starts = { (choices: String) in
      token.starts(as: try Choices(parsing: choices).choices)
    }
    #expect(try starts("1/1"))
    #expect(try starts("1/1 124/255 3/3"))
    #expect(try !starts("0/1"))
  }
}
