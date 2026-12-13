import Testing

@testable import Proptastic

@Suite struct StringsTests {
  @Test func theGoldenChoicesDrawTheGoldenString() throws {
    let text = "1/1 233/1112063 1/1 105/1112063 1/1 64/1112063 1/1 126464/1112063 0/1"
    #expect(try replayed(strings(), text) == ("é\n\"😀", text))
    #expect(try replayed(strings(), "") == ("", "0/1"))
  }

  /// E17: a length counts characters as strings draw them, Unicode scalars, while `count` counts
  /// extended grapheme clusters.
  @Test func aLengthCountsScalarsAndItsLeastTakesNoFlags() throws {
    #expect(try replayed(strings().ofLength(2), "126464 1 1") == ("😀b", "126464/1112063 1/1112063"))
    let between = strings().ofLength(atLeast: 1, atMost: 2)
    #expect(try replayed(between, "3") == ("d", "3/1112063 0/1"))
    #expect(try replayed(between, "3 1 4 1") == ("de", "3/1112063 1/1 4/1112063"))
    #expect(try replayed(strings().ofLength(...1), "1 0 1") == ("a", "1/1 0/1112063"))
    let long = try replayed(strings(), Array(repeating: "1 0", count: 300).joined(separator: " "))
    #expect(long.value.unicodeScalars.count == 100)
    let (accented, _) = try replayed(strings().ofLength(2), "0 \(StringOrder.place(of: "\u{301}"))")
    #expect(accented.unicodeScalars.count == 2 && accented.count == 1 && accented == "á")
  }

  @Test func eachWayToWriteALengthSizesTheString() throws {
    let lengths: [(domain: Strings, lengths: ClosedRange<Int>)] = [
      (strings().ofLength(atLeast: 3), 3...100), (strings().ofLength(atMost: 4), 0...4),
      (strings().ofLength(2...5), 2...5), (strings().ofLength(2..<5), 2...4),
      (strings().ofLength(60...), 60...120), (strings().ofLength(..<8), 0...7),
      (strings().ofLength(...8), 0...8),
    ]
    for (domain, lengths) in lengths {
      #expect(domain.spec.sizing.least...domain.spec.sizing.most == lengths)
      #expect(domain.refusal == nil)
    }
  }

  @Test func aLengthWithNothingBetweenItsBoundsIsRefusedAsWritten() {
    #expect(
      refusal(strings().ofLength(atLeast: 9, atMost: 3)) == """
        proptastic: ofLength(atLeast: 9, atMost: 3) has no lengths, because 9 is above 3.
        Swap the bounds, or drop one:
          ofLength(atLeast: 3, atMost: 9)
        """)
    #expect(
      refusal(strings().ofLength(..<0)) == """
        proptastic: ofLength(..<0) has no lengths, because no length is below 0.
        Take its end in:
          ofLength(...0)
        """)
    #expect(
      refusal(strings().ofLength(-1))
        == "proptastic: ofLength(-1) has no lengths, because a length is 0 or more.")
    #expect(refusal(strings().ofLength(3..<3))?.hasPrefix("proptastic: ofLength(3..<3)") == true)
    let first = strings().ofLength(-1).ofLength(atLeast: 9, atMost: 3)
    #expect(refusal(first) == refusal(strings().ofLength(-1)))
  }

  @Test func nonEmptyIsOneCharacterOrMore() throws {
    #expect(try replayed(strings().nonEmpty(), "") == ("a", "0/1112063 0/1"))
    #expect(try replayed(strings().ofLength(0).nonEmpty(), "5") == ("f", "5/1112063"))
  }

  @Test func aStringIsItsLeastAndAbout7MoreUnlessItsAverageIsSaid() {
    #expect(strings().more == moreChance)
    #expect(strings().averageLength(3).more == 0.75)
    #expect(strings().ofLength(atLeast: 2).averageLength(5).more == 0.75)
    #expect(strings().ofLength(atLeast: 4).averageLength(2).more == 0)
    #expect(strings().nonBlank().averageLength(1).more == 0)
    let averaged = strings().averageLength(20).ofLength(...1000)
    let drawn = sampled(averaged, seed: 7, count: 2000)
    let average = Double(drawn.map(\.unicodeScalars.count).reduce(0, +)) / 2000
    #expect((18.0..<22.0).contains(average), "\(average)")
  }

  @Test func anAverageLengthMustBeALength() {
    for average in [-1, Double.nan, .infinity] {
      #expect(
        refusal(strings().averageLength(average))
          == "proptastic: averageLength() needs a length of 0 or more, not \(average).")
    }
    #expect(strings().averageLength(0).more == 0)
  }

  @Test func anAlphabetsCharactersAreDrawnEvenlyTheFirstTheSimplest() throws {
    let dna = strings().from("ACGT").ofLength(4)
    #expect(try replayed(dna, "0 3 2 9") == ("ATGT", "0/3 3/3 2/3 3/3"))
    let several = strings().from(.digits, "x").ofLength(1)
    #expect(try replayed(several, "10") == ("x", "10/10"))
    #expect(try replayed(strings().from("a", "bc").ofLength(1), "2") == ("c", "2/2"))
    let none = "proptastic: from() needs at least one character."
    #expect(refusal(strings().from("")) == none)
    #expect(refusal(strings().from()) == none)
    #expect(try replayed(strings().from("ab").from().ofLength(1), "1").value == "b")
    #expect(refusal(strings().from(.letters)) == nil)
  }

  /// Decision 96: every scalar Swift calls whitespace is one `nonBlank()` knows.
  @Test func swiftsWhitespaceIsAllNonBlanksWhitespace() {
    let scalars = (0...0x10FFFF).compactMap(Unicode.Scalar.init(_:))
    for scalar in scalars where scalar.properties.isWhitespace {
      #expect(whitespaceScalars.contains(scalar), "\(scalar.value)")
    }
    let separators = whitespaceScalars.filter { scalar in !scalar.properties.isWhitespace }
    #expect(separators == ["\u{1c}", "\u{1d}", "\u{1e}", "\u{1f}"])
  }

  @Test func aBlankStringHasOnePlaceDrawnAgainFromTheRest() throws {
    let spaced = strings().from(" a\t").nonBlank()
    #expect(try replayed(spaced, "0 1 1 0") == (" a", "0/2 1/1 1/2 0/1"))
    // " \t", all whitespace: its second place drawn again from "a".
    #expect(try replayed(spaced, "0 1 2 0 1") == (" a", "0/2 1/1 2/2 0/1 1/1 0/0"))
    let unicode = strings().nonBlank().ofLength(1)
    #expect(try replayed(unicode, "105 0 0") == ("a", "105/1112063 0/0 0/1112034"))
    for text in sampled(strings().nonBlank(), seed: 9, count: 500) {
      let blank = text.unicodeScalars.allSatisfy(whitespaceScalars.contains)
      #expect(!blank, "\(text.debugDescription)")
    }
  }

  @Test func aStringThatCantHelpBeingBlankIsRefused() {
    #expect(
      refusal(strings().ofLength(0).nonBlank())
        == "proptastic: nonBlank() needs room for a character: a longest length of 1 or more.")
    #expect(
      refusal(strings().from(.whitespace).nonBlank())
        == "proptastic: nonBlank() needs a character that isn't whitespace in the alphabet.")
    #expect(refusal(strings().nonBlank().ofLength(0)) != nil)
    #expect(strings().ofLength(1).nonBlank().least == 1)
    #expect(strings().ofLength(atMost: 4).nonBlank().least == 1)
    #expect(strings().ofLength(3).nonBlank().least == 3)
    #expect(strings().ofLength(atMost: 4).least == 0)
    #expect(!strings().ofLength(0).nonBlank().spec.nonBlank)
  }

  @Test func aSingleLineLeavesLineBreaksOutByTheirPlace() throws {
    #expect(try replayed(strings().singleLine().ofLength(1), "105") == ("\u{e}", "105/1112056"))
    let alphabet = strings().from("\na\r").singleLine().ofLength(2)
    #expect(try replayed(alphabet, "0 9") == ("aa", "0/0 0/0"))
    for text in sampled(strings().singleLine(), seed: 4, count: 300) {
      #expect(!text.unicodeScalars.contains(where: lineBreaks.contains), "\(text.debugDescription)")
    }
    #expect(
      refusal(strings().from("\n\r").singleLine())
        == "proptastic: singleLine() leaves no characters: the alphabet is only line breaks.")
  }

  @Test func aBlankSingleLineMendsFromNeither() throws {
    let domain = strings().from("\n a").singleLine().nonBlank().ofLength(1)
    #expect(try replayed(domain, "0 0 0") == ("a", "0/1 0/0 0/0"))
  }

  @Test func atRandomStringsAreMostlyShortAndLeanToAwkwardCharacters() {
    let drawn = sampled(strings(), seed: 1, count: 1000)
    let empty = drawn.filter(\.isEmpty).count
    #expect((80..<180).contains(empty), "\(empty)")
    let characters = drawn.map(\.unicodeScalars.count).reduce(0, +)
    #expect((6000..<8000).contains(characters), "\(characters)")
    let pastASCII = drawn.filter { text in !text.unicodeScalars.allSatisfy(\.isASCII) }.count
    #expect(pastASCII > 500, "\(pastASCII)")
  }

  /// Decision 152: a first character drawn as an edge is a formula trigger one time in 8, each as
  /// likely; later characters lean to none of them more than to any edge.
  @Test func aFirstCharacterLeansToTheFormulaTriggers() {
    let firsts = sampled(strings().ofLength(1...3), seed: 9, count: 16_000)
    let starting = firsts.filter { text in text.hasPrefix("＝") }.count
    // One in four is an edge, one in 8 of those `＝`'s and the triggers', one in 99 of the rest:
    // about 0.68%, which no plain draw reaches.
    #expect((70..<150).contains(starting), "\(starting)")
    let later = firsts.filter { text in text.unicodeScalars.dropFirst().contains("＝") }.count
    #expect(later < starting, "\(later) \(starting)")
    let alphabet = sampled(strings().from("ab=").ofLength(1), seed: 9, count: 2000)
    let equals = alphabet.filter { text in text == "=" }.count
    #expect((550..<800).contains(equals), "\(equals)")
  }

  @Test func anEqualStringDomainIsOneAskedTheSame() {
    #expect(strings() == strings())
    #expect(strings().nonBlank() != strings())
    #expect(strings().from(.letters) == strings().from(.lowercase, .uppercase))
  }
}
