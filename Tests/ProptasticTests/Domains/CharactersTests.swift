import Testing

@testable import Proptastic

@Suite struct CharactersTests {
  /// The line breaks left out in the tests: all but next line and the paragraph separator.
  let leftOut: [Unicode.Scalar] = ["\n", "\u{b}", "\u{c}", "\r", "\u{2028}"]

  /// The characters at `places` in strings' order, as one string.
  func text(_ places: [UInt64]) -> String {
    String(String.UnicodeScalarView(places.map(StringOrder.scalar(at:))))
  }

  @Test func theOrderIsPrintableASCIIThenTheControlsThenTheRest() {
    #expect(text(Array(0..<StringOrder.everyday)) == .printableASCII)
    let controls = (StringOrder.everyday..<StringOrder.everyday + 34).map { index in
      StringOrder.scalar(at: index).value
    }
    #expect(controls == Array(0..<32) + [0x7F, 0x80])
  }

  /// The golden id's `"é\n\"😀"`, from 233, 105, 64 and 126464.
  @Test func theGoldenCharactersAreAtTheirPlaces() {
    let golden: [(UInt64, Unicode.Scalar)] = [(233, "é"), (105, "\n"), (64, "\""), (126_464, "😀")]
    for (index, scalar) in golden {
      #expect(StringOrder.place(of: scalar) == index)
      #expect(StringOrder.scalar(at: index) == scalar)
    }
  }

  @Test func theOrderSkipsTheSurrogatesAndEndsAtTheLastCharacter() {
    let before = StringOrder.place(of: "\u{d7ff}")
    #expect(StringOrder.place(of: "\u{e000}") == before + 1)
    #expect(StringOrder.scalar(at: before) == "\u{d7ff}")
    #expect(StringOrder.scalar(at: before + 1) == "\u{e000}")
    #expect(StringOrder.place(of: "\u{10ffff}") == StringOrder.bound)
    #expect(StringOrder.scalar(at: StringOrder.bound) == "\u{10ffff}")
    #expect(StringOrder.bound == 1_112_063)
    #expect(StringOrder.scalar(at: StringOrder.bound + 1) == "a")
    #expect(StringOrder.place(of: "\u{7f}") == 127)
    #expect(StringOrder.place(of: "\u{1f}") == 126)
    #expect(StringOrder.place(of: "\u{20}") == 62)
    #expect(StringOrder.place(of: "\u{80}") == 128)
    #expect(StringOrder.place(of: "\u{ff}") == 255)
  }

  @Test func eachPlaceDrawsTheCharacterWhosePlaceItIs() {
    let places = Array(0..<300) + Array(stride(from: 0, through: StringOrder.bound, by: 997))
    for index in places + [StringOrder.bound] {
      #expect(StringOrder.place(of: StringOrder.scalar(at: index)) == index, "\(index)")
    }
  }

  /// E26: a `Character` is drawn as one character of strings, one choice, its place.
  @Test func aCharacterIsOneChoiceItsPlace() throws {
    let all = CodePoints.all
    #expect(try replayed(all, "0") == ("a", "0/1112063"))
    #expect(try replayed(all, "233") == ("é", "233/1112063"))
    #expect(try replayed(all, "9999999") == ("\u{10ffff}", "1112063/1112063"))
  }

  /// Java's fifty, then the contract's later edges after them, so the fifty keep their places
  /// (decisions 143, 144, 147, 152 and 156).
  @Test func theEdgesAreJavasFiftyThenTheSurveysEachAtItsPlace() {
    let edges = CodePoints.all.edges.map(StringOrder.scalar(at:))
    #expect(edges.count == 95)
    #expect(edges == stringEdges)
    #expect(Array(edges[..<3]) == ["\\", "|", "\""])
    #expect(Array(edges[48..<50]) == ["\u{5d0}", "\u{627}"])
    let later = text(Array(CodePoints.all.edges[50...]))
    #expect(later == "ßİıΣς\u{212a}ſﬁǅ${}()[].*+?^`٠١٢٣٤٥٦٧٨٩०０１²=-@＝ᴮＡℌаΑ")
    #expect(edges[50...].allSatisfy { edge in edge.value <= 0xFFFF })
  }

  /// Decision 147: each of the digits is numeric to Swift and none parses as a number.
  @Test func theDigitsAreNumericAndNoneParses() {
    for digit in stringEdges[72..<86] {
      #expect(Character(digit).isNumber, "\(digit)")
      #expect(UInt32(String(digit)) == nil, "\(digit)")
    }
  }

  /// Decision 143: each letter changes its length, or crosses into ASCII, when its case changes,
  /// or has no one case.
  @Test func theLettersBreakWhatCaseMappingKeeps() {
    #expect("ß".uppercased() == "SS")
    #expect("İ".lowercased().unicodeScalars.count == 2)
    #expect("ı".uppercased() == "I")
    #expect("\u{212a}".lowercased() == "k")
    #expect("ſ".uppercased() == "S")
    #expect("ﬁ".uppercased() == "FI")
    #expect(!Character("ǅ").isUppercase && !Character("ǅ").isLowercase)
  }

  /// Decisions 152 and 155: the triggers, and a string's edges with the clusters after the
  /// triggers and before the confusables, each cluster's characters' places; one with a character
  /// left out is left out whole.
  @Test func aStringsEdgesHoldTheClustersAndItsFirstCharacterTheTriggers() throws {
    let all = CodePoints.all
    #expect(all.triggers.map(StringOrder.scalar(at:)) == ["=", "+", "-", "@", "＝", "\t", "\r"])
    #expect(all.inStrings.count == 99)
    #expect(all.inStrings[90..<94].map(text) == graphemeClusters)
    #expect(text(all.inStrings[89]) == "＝")
    #expect(text(all.inStrings[94]) == "ᴮ")
    let without = all.without(["\r", "\u{200d}"])
    #expect(without.triggers.count == 6)
    #expect(without.inStrings.count == 96)
    let source = Source.replay(try Choices(parsing: "5"))
    #expect(all.plain(source) == "f")
    #expect(source.choices.text == "5/1112063")
  }

  @Test func atRandomAboutOneCharacterInFourIsAnEdge() {
    let drawn = sampled(CodePoints.all, seed: 3, count: 4000).map { character in
      character.unicodeScalars.first ?? "a"
    }
    let edges = drawn.filter(stringEdges.contains).count
    // A quarter as edges, and more where the rest draws one of the edges in printable ASCII.
    #expect((1000..<1500).contains(edges), "\(edges)")
    let everyday = drawn.filter { scalar in
      StringOrder.place(of: scalar) < StringOrder.everyday && !stringEdges.contains(scalar)
    }
    #expect(everyday.count > 1000, "\(everyday.count)")
  }

  @Test func charactersLeftOutAreNeverDrawnAndTheRestKeepTheirOrder() throws {
    let breaks = CodePoints.all.without(leftOut)
    // '\t' is 104, '\n' to '\r' 105 to 108, so 105 draws what was 109.
    #expect(try replayed(breaks, "104") == ("\t", "104/1112058"))
    #expect(try replayed(breaks, "105") == ("\u{e}", "105/1112058"))
    #expect(try replayed(breaks, "99999999") == ("\u{10ffff}", "1112058/1112058"))
    let around = StringOrder.place(of: "\u{2027}") - 4
    #expect(try replayed(breaks, "\(around)").value == "\u{2027}")
    #expect(try replayed(breaks, "\(around + 1)").value == "\u{2029}")
    #expect(breaks.without(["\n"]) == breaks, "leaving one out twice")
    for character in sampled(breaks, seed: 5, count: 2000) {
      #expect(!leftOut.contains { scalar in Character(scalar) == character }, "\(character)")
    }
  }

  @Test func theEdgesLeftInKeepTheirCharacters() {
    let breaks = CodePoints.all.without(leftOut)
    let left = breaks.edges.map { index in StringOrder.scalar(at: breaks.place(at: index)) }
    #expect(left == stringEdges.filter { edge in !leftOut.contains(edge) })
  }

  @Test func anAlphabetDrawsEachCharacterEvenlyTheFirstTheSimplest() throws {
    let letters = Letters.alphabet(["x", "y", "x"])
    let source = Source.replay(try Choices(parsing: "0 1 7"))
    #expect([letters.draw(source), letters.draw(source), letters.draw(source)] == ["x", "y", "x"])
    #expect(source.choices.text == "0/2 1/2 2/2")
    let random = Source.random(11)
    let xs = (0..<3000).filter { _ in letters.draw(random) == "x" }.count
    #expect((1850..<2150).contains(xs), "\(xs)")
  }

  @Test func anAlphabetLeavesCharactersOutByValue() {
    let letters = Letters.alphabet(["a", "\n", "b"])
    #expect(letters.without(["\n"]) == .alphabet(["a", "b"]))
    #expect(!letters.isEmpty)
    #expect(letters.without(["a", "\n", "b"]).isEmpty)
    let all = Letters.all(.all)
    #expect(!all.without(["a"]).isEmpty)
    #expect(all.without(["a"]) == .all(CodePoints.all.without(["a"])))
  }
}
