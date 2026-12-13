import Testing

@testable import Proptastic

/// `count` strings `pattern` draws at random from `seed`, and why the source stopped, nil when
/// every draw matched.
private func drawn(_ pattern: String, seed: UInt64 = 7, count: Int = 100) -> (
  strings: [String], stopped: String?
) {
  let source = Source.random(seed)
  let domain = strings().matching(pattern)
  let strings = (0..<count).map { _ in source.draw(domain) }
  return (strings, source.refusal)
}

/// Whether `Regex` matches `text` in full with `pattern`, a scalar at a time.
private func matches(_ pattern: String, _ text: String) throws -> Bool {
  try Regex(pattern).matchingSemantics(.unicodeScalar).wholeMatch(in: text) != nil
}

/// The string `pattern` draws from the choices `text`, and the choices it drew.
private func replayed(_ pattern: String, _ text: String) throws -> (value: String, choices: String)
{
  try replayed(strings().matching(pattern), text)
}

@Suite struct MatchingTests {
  @Test(arguments: [
    #"[A-Z]{3}-\d{4}"#, "^(cat|dog|bird)s?$", "a+b*c?", ".*", #"[^"\\]*"#,
    #"\w+@\w+\.(com|org)"#, "(?:ab|cd){2,4}", #"(?<year>\d{4})-(?P<month>0[1-9]|1[0-2])(?'d'\d)"#,
    #"[\s\S]{0,3}"#, #"\x41é\x{1F600}\tB\U0001F601\u{43 44}+\o{105}\0106\N{U+47}"#,
    #"\N{latin_small_letter h}\x\x4"#, "[a-c-]+", "a{2}b{1,}c{0,2}?d{,2}e{ 1 , 2 }+f{3}",
    #"[\D&]{1,2}"#, #"\.\[\]\(\)\{\}"#, "[^a-z]", "x|", "a]b}", #"[a][\x{1F600}]"#, "(|a)b",
    #"\W\S\h\H\v\V[a[bc]][^[a]]"#, #"\Aab\z"#, #"\Ga\Z"#, #"[\x{D000}-\x{E000}]"#, "a{x}{,}{",
    #"\Qa.b\Ec"#, "(?#a comment)x", #"[\Q]\E\b\n-\r\d-]"#, #"[\x41-\x{5A}a-\u{7A}\o{60}-\071]"#,
    #"\e\a\f\r\n\-\ "#, "a{2}?b*+c++", "[^ab-]+", #"[:a][:a:b]"#, #"\w+Ω[^\W]+Ω[\w\d]Ω"#,
    #"[^[^\w]]Ω[\W]Ω\WΩ"#, #"\QaE\E\Qa\b\E\x414\01234\u00414[\N{U+41}]"#, "a(?#c)b|c", #"\Qa\"#,
  ])
  func everyDrawMatchesInFull(pattern: String) throws {
    let (strings, stopped) = drawn(pattern)
    #expect(stopped == nil)
    for text in strings {
      #expect(try matches(pattern, text), "\(pattern) drew \(text.debugDescription)")
    }
  }

  @Test func aMatchsChoicesAreItsAlternativesRepeatsAndCharacters() throws {
    // Each character of a small class is one even choice among them, a literal's among one.
    // `\d` is every scalar with a numeric type, as `Regex` reads it a scalar at a time: 2,002 by
    // Swift 6.2's Unicode, more by a later one's.
    let digits = Shorthands.digit.size
    #expect(digits >= 2002)
    #expect(try replayed(#"[A-Z]{2}-\d"#, "25 1 0 3") == ("ZB-3", "25/25 1/25 0/0 3/\(digits - 1)"))
    // An alternative is one choice; a repeat with no most draws a flag before each past its
    // least.
    #expect(
      try replayed("(cat|dog)s*", "1 0 0 0 1 0 1 0 0")
        == ("dogss", "1/1 0/0 0/0 0/0 1/1 0/0 1/1 0/0 0/1"))
    #expect(try replayed("(cat|dog)s*", "") == ("cat", "0/1 0/0 0/0 0/0 0/1"))
    #expect(try replayed("a|b|c", "2") == ("c", "2/2 0/0"))
    // A comment draws nothing, and the alternation goes on after it.
    #expect(try replayed("a(?#c)b|c", "1").value == "c")
    #expect(try replayed(#"\u00414"#, "").value == "A4")
    #expect(try replayed("[:]", "") == (":", "0/0"))
    // All zeros is the simplest: what a counterexample shrinks to.
    #expect(try replayed(#"[A-Z]{3}-\d{4}"#, "").value == "AAA-0000")
  }

  @Test func aRepeatDrawsItsLeastAndWithNoMostAtMost100More() throws {
    let ones = Array(repeating: "1", count: 9).joined(separator: " ")
    #expect(try replayed("a{3,5}", ones).value == "aaaaa")
    #expect(try replayed("a{2,}", "") == ("aa", "0/0 0/0 0/1"))
    let flags = Array(repeating: "1 0", count: 300).joined(separator: " ")
    #expect(try replayed("a{2,}", flags).value.count == 102)
    #expect(try replayed("a+", "0 " + flags).value.count == 101)
    #expect(try replayed("a{,2}", flags).value == "aa")
    #expect(try replayed("a{ 2 }", "").value == "aa")
    #expect(try replayed("a{2}{", "").value == "aa{")
  }

  @Test func aLargeClassLeansAsStringsDoAndAMiddlingOneDrawsByCodePoint() throws {
    // `.` and `[^a]` hold most of Unicode: the character strings' order draws, or the next held.
    // `.` leaves out the line ends: line feed, the vertical tab, form feed and carriage return
    // come one after another in strings' order.
    let lineFeed = StringOrder.place(of: "\n")
    #expect(try replayed(".", "0").value == "a")
    #expect(try replayed(".", "\(lineFeed)").value == "\u{E}")
    #expect(try replayed("[^a]", "0").value == "b")
    #expect(try replayed(#"[^\x{10FFFF}]"#, "\(StringOrder.bound)").value == "a")
    #expect(try replayed(#"[^\x{80}]"#, "\(StringOrder.place(of: "\u{80}"))").value == "\u{81}")
    // At random they lean to the edges, as strings do: one character in four.
    let alphanumerics = Set(String.letters.unicodeScalars).union(String.digits.unicodeScalars)
    let edges = drawn(".", seed: 3, count: 500).strings.count { text in
      text.unicodeScalars.contains { scalar in !alphanumerics.contains(scalar) }
    }
    #expect(edges > 125)
    // `\w` holds too few for that and too many to list: it draws by code point, `A` first, as
    // it draws only the alphabetic scalars.
    #expect(try replayed(#"\w"#, "0").value == "A")
    #expect(try replayed(#"\w"#, "26").value == "a")
    #expect(try replayed(#"[\x{0}-\x{3}\x{10000}-\x{1FFFF}]"#, "4").value == "\u{10000}")
  }

  @Test func aClassOfUpTo4096IsListedSimplestFirstAndOneOfMostOfUnicodeLeans() throws {
    // In strings' order, `a` comes before `0`, though not by code point.
    #expect(try replayed("[0a]", "0").value == "a")
    #expect(try replayed(#"[\x{0}-\x{FFF}]"#, "0") == ("a", "0/4095"))
    #expect(try replayed(#"[\x{0}-\x{1000}]"#, "0") == ("\0", "0/4096"))
    // Half of the code points below U+10FFFF, the surrogates aside, is most of Unicode.
    #expect(try replayed(#"[\x{0}-\x{887FE}]"#, "0").value == "a")
    #expect(try replayed(#"[\x{0}-\x{887FD}]"#, "0").value == "\0")
    // Printable ASCII and the controls are each a place; the rest a range by code point.
    #expect(try replayed(#"[^\x{0}-\x{7E}]"#, "127").value == "\u{7F}")
    let eighty = #"[\x{0}-\x{80}\x{100}-\x{10FFFF}]"#
    #expect(try replayed(eighty, "128").value == "\u{80}")
    #expect(try matches(eighty, "\u{80}"))
    // A character at the end of one of its ranges is held.
    #expect(try replayed("[^b]", "0").value == "a")
  }

  @Test func wordNeverDrawsADigitOrUnderscore() throws {
    // `Regex` matches them with `\w` only before a scalar below U+0300, so they're never drawn.
    #expect(!Shorthands.word.sure.holds(0x33) && !Shorthands.word.sure.holds(0x5F))
    #expect(try replayed(#"[^\W]"#, "0").value == "A")
    #expect(try replayed(#"[\w3]"#, "0").value == "3")
    #expect(refusal(strings().matching(#"[^\w\W]"#)) != nil)
  }

  @Test func aClasssSizeLeavesOutTheSurrogates() throws {
    let every = ScalarSet([0...ScalarSet.last])
    #expect(every == ScalarSet([0...0xD7FF, 0xE000...ScalarSet.last]))
    #expect(every.size == StringOrder.bound + 1)
    #expect(every.inverted.ranges.isEmpty)
    #expect(ScalarSet([0xD800...0xDFFF]).ranges.isEmpty)
    #expect(ScalarSet([5...9, 1...2, 3...4, 7...12]) == ScalarSet([1...12]))
    #expect(ScalarSet([1...2, 4...5]).ranges.count == 2)
    #expect(ScalarSet([1...2]).inverted == ScalarSet([0...0, 3...ScalarSet.last]))
    #expect(ScalarSet([0...0x10_FFFE]).inverted == ScalarSet([ScalarSet.last...ScalarSet.last]))
    #expect(try replayed(#"[\x{D7FF}-\x{E000}]"#, "1") == ("\u{E000}", "1/1"))
  }

  @Test func eachAlternativeIsAsLikelyAsAnother() {
    let animals = drawn("cat|dog|bird|fish", seed: 0x5eed, count: 500).strings
    for animal in ["cat", "dog", "bird", "fish"] {
      #expect((90..<160).contains(animals.count { drawn in drawn == animal }), "\(animal)")
    }
  }

  @Test func aRepeatWithNoMostIsAboutSevenMore() {
    let lengths = drawn("a*", seed: 0x5eed, count: 500).strings.reduce(0) { total, text in
      total + text.count
    }
    #expect((5.5..<8.5).contains(Double(lengths) / 500))
  }
}
