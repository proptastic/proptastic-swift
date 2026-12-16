import Testing

@testable import Proptastic

@Suite struct MatchingRefusalsTests {
  @Test(arguments: [
    ("(?=a)a", "a lookaround, (?=, at 0"), ("b(?!a)", "a lookaround, (?!, at 1"),
    ("(?<n>a)(?P=n)", "a back reference, (?P=, at 7"), (#"(a)\1"#, #"a back reference, \1, at 3"#),
    (#"(?<n>a)\k<n>"#, #"a back reference, \k, at 7"#),
    (#"(a)\g{1}"#, #"a back reference, \g, at 3"#), (#"\bword"#, #"a boundary, \b, at 0"#),
    (#"a\B"#, #"a boundary, \B, at 1"#), (#"\y"#, #"a boundary, \y, at 0"#),
    (#"\Y"#, #"a boundary, \Y, at 0"#), ("(?i)abc", "a flag, (?i), at 0"),
    ("(?i:a)", "a flag, (?i:, at 0"), ("(?)", "a flag, (?), at 0"),
    ("(?>a)", "an atomic group, (?>, at 0"),
    ("(*atomic:a)", "a group proptastic can't draw, (*, at 0"),
    (#"\p{L}"#, #"a Unicode property, \p, at 0"#), (#"\P{L}"#, #"a Unicode property, \P, at 0"#),
    (#"[a\p{L}]"#, #"a Unicode property, \p, at 2"#),
    (#"[\P{L}]"#, #"a Unicode property, \P, at 1"#),
    ("[[:alpha:]]", "a Unicode property, [:alpha:], at 1"),
    ("[:alpha:]", "a Unicode property, [:alpha:], at 0"), (#"a|\b"#, #"a boundary, \b, at 2"#),
    (#"(\b)*"#, #"a boundary, \b, at 1"#), ("[a-z&&[^b]]", "a class intersection, &&, at 4"),
    ("[a-z--b]", "a class difference, --, at 4"),
    ("[a-z~~b]", "a class symmetric difference, ~~, at 4"),
    ("a^b", "an anchor inside the expression, ^, at 1"),
    ("(a$)", "an anchor inside the expression, $, at 2"),
    ("é$b", "an anchor inside the expression, $, at 1"),
    (#"a\Ab"#, #"an anchor inside the expression, \A, at 1"#),
    (#"a\Gb"#, #"an anchor inside the expression, \G, at 1"#),
    (#"a\zb"#, #"an anchor inside the expression, \z, at 1"#),
    (#"a\Zb"#, #"an anchor inside the expression, \Z, at 1"#),
    (#"[^\s\S]"#, #"a class that holds no character, [^\s\S], at 0"#),
    (#"\R"#, #"a line break, \R, at 0"#), (#"\X"#, #"a grapheme cluster, \X, at 0"#),
    (#"a\N{BEL}"#, #"a named character, \N{BEL}, at 1"#),
    (#"[\N{BEL}]"#, #"a named character, \N{BEL}, at 1"#),
    (#"\N{XXAB}"#, #"a named character, \N{XXAB}, at 0"#),
    ("[a--b]", "a class difference, --, at 2"),
  ])
  func whatDoesntDrawACharacterIsRefusedByName(pattern: String, what: String) {
    let expected = "proptastic: matching() can't draw \(what) in \(pattern)"
    #expect(refusal(strings().matching(pattern)) == expected)
  }

  @Test func anExpressionRegexCantCompileIsRefusedWithItsReason() throws {
    let message = try #require(refusal(strings().matching("[a-")))
    #expect(message.hasPrefix("proptastic: matching() needs a regular expression: "))
    #expect(message.count > "proptastic: matching() needs a regular expression: ".count)
    // A quantifier on a quantifier is one: `Regex` doesn't compile `a{2}{3}`; nor a lookbehind.
    for pattern in ["a{2}{3}", "a(?<!a)b", "(?<=a)b"] {
      let refused = try #require(refusal(strings().matching(pattern)))
      #expect(refused.hasPrefix("proptastic: matching() needs a regular expression: "))
    }
  }

  @Test func aStringsBoundsOrAlphabetCantBeMixedWithARegex() {
    let refused =
      "proptastic: matching() sets a string's length and characters itself: call it on strings() "
      + "alone."
    #expect(refusal(strings().ofLength(...3).matching("a+")) == refused)
    #expect(refusal(strings().from("ab").matching("a+")) == refused)
    // A refusal already made is the one said.
    #expect(refusal(strings().from().matching("a")) == refusal(strings().from()))
    #expect(refusal(strings().matching("a+")) == nil)
  }

  @Test func aRefusedMatchDrawsNothing() throws {
    let refused = strings().matching("(?=a)")
    #expect(try replayed(refused, "1 2 3") == ("", ""))
  }

  @Test func aDrawTheRegexDoesntMatchIsABugThatStopsTheRun() {
    let matching = strings().matching("a")
    let source = Source.random(1)
    #expect(matching.checked("a", by: source) == "a")
    #expect(source.refusal == nil)
    #expect(matching.checked("b\n", by: source) == "b\n")
    #expect(
      source.refusal
        == #"proptastic: matching() drew "b\n", which a doesn't match: a bug in proptastic."#)
    _ = matching.checked("c", by: source)
    #expect(source.refusal?.contains(#""b\n""#) == true)
  }

  @Test func aPropertyOverAMatchRunsAndOneRefusedSaysWhy() async throws {
    let seen = Seen()
    let codes = strings().matching(#"[A-Z]{3}-\d{4}"#)
    let quiet = await reported { reporting in
      await forAll(codes).tries(20).allow("nondeterministic", "it counts its tries").check(
        reporting: reporting
      ) { code in seen.add(code) }
    }
    #expect(quiet.isEmpty)
    #expect(seen.all.count == 20)
    let refused = await reported { reporting in
      await forAll(strings().matching(#"\b"#)).check(reporting: reporting) { _ in }
    }
    #expect(refused == [#"proptastic: matching() can't draw a boundary, \b, at 0 in \b"#])
  }

  /// The shorthands read each scalar as `Regex` does a scalar at a time, alone and before `Ω`:
  /// those where the properties part, and a spread through the rest of Unicode. A class is sure of
  /// a scalar `Regex` matches in both places, and unsure of one it matches in only one: an ASCII
  /// digit and `_` for `\w` and `\W`.
  @Test func theShorthandsHoldWhatRegexMatches() throws {
    let telling: [UInt32] = [
      0x9, 0xA, 0xB, 0xD, 0x20, 0x30, 0x39, 0x41, 0x5F, 0x85, 0xA0, 0xB2, 0xBD, 0x300, 0x660,
      0x2028,
      0x3000, 0x4E00, 0x1F600,
    ]
    let spread = stride(from: UInt32(0), through: ScalarSet.last, by: 7919).filter { point in
      !(0xD800...0xDFFF).contains(point)
    }
    for letter in ["d", "D", "w", "W", "s", "S", "h", "H", "v", "V"] {
      let set = try #require(Shorthands.set(Unicode.Scalar(letter) ?? "x"))
      for point in telling + spread {
        let text = String(ScalarSet.scalar(point))
        let alone = try matches(#"\"# + letter, text)
        let beforeOmega = try matches(#"\"# + letter + "Ω", text + "Ω")
        #expect(set.sure.holds(point) == (alone && beforeOmega), "\\\(letter) \(point)")
        #expect(set.unsure.holds(point) == (alone != beforeOmega), "\\\(letter) \(point)")
      }
    }
    #expect(Shorthands.set("q") == nil)
  }
}

/// Whether `Regex` matches `text` in full with `pattern`, a scalar at a time.
private func matches(_ pattern: String, _ text: String) throws -> Bool {
  try Regex(pattern).matchingSemantics(.unicodeScalar).wholeMatch(in: text) != nil
}
