import Foundation
import Testing

@testable import Proptastic

@Suite struct NamedTests {
  @Test func severalNamedDrawsAreNamedOnTheCounterexampleAndInThePinsComments() async throws {
    let package = try Package()
    let property = forAll(Digits().named("lo"), Digits(), Digits().named("h\u{202e}"))
    let issues = await reported { reporting in
      let seeded = property.seed(0x5eed)
      await seeded.check(reporting: reporting, keeping: package.origin) { low, _, _ in
        #expect(low < 5)
      }
    }
    #expect(
      try #require(issues.only).hasSuffix(
        #"  shrunk counterexample: lo = 5, 0, h\u{202e} = 0"# + "\n"
          + #"          fails for any: value 2 of 3, h\u{202e}"# + "\n"
          + #"                 pin it: .example(/* lo */ 5 as UInt64, 0 as UInt64, "#
          + #"/* h\u{202e} */ 0 as UInt64)"# + "\n"
          + #"  ! value 2 of 3 has no name: name its domain with .named("…")"#))
    let event = try package.event()
    let counterexample = try #require(event["counterexample"] as? [String: Any])
    #expect(counterexample["text"] as? String == #"lo = 5, 0, h\u{202e} = 0"#)
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.map { $0["name"] as? String } == ["lo", nil, #"h\u{202e}"#])
    #expect(values.map { $0["text"] as? String } == ["5", "0", "0"])
    #expect(event["failsForAny"] as? [String] == ["value 2 of 3", #"h\u{202e}"#])
  }

  @Test func oneNamedDrawIsNamedOnTheCounterexampleButNotInThePin() async throws {
    let issues = await reported { reporting in
      await forAll(Digits().named("digit")).seed(0x5eed).check(reporting: reporting) { digit in
        #expect(digit < 5)
      }
    }
    #expect(
      try #require(issues.only).hasSuffix(
        "  shrunk counterexample: digit = 5\n                 pin it: .example(5 as UInt64)"))
  }

  @Test func edgesExcludingAndWrittenAsKeepTheNameAndMapLosesIt() {
    let named = Digits().named("digit")
    #expect(name(of: named.edges(9)) == "digit")
    #expect(name(of: named.excluding(3)) == "digit")
    #expect(name(of: named.writtenAs { digit in "\(digit)" }) == "digit")
    #expect(name(of: named.map { digit in digit }) == nil)
    #expect(name(of: Digits()) == nil)
  }

  @Test func aNamedDrawDrawsAndShrinksAsItsDomainDoes() {
    let plain = integers(UInt8.self).atLeast(3)
    #expect(plainChoices(of: plain.named("n"), 7) == plainChoices(of: plain, 7))
    #expect(plainChoices(of: plain.named("n"), 7) != nil)
  }

  @Test func aLabelThatCantSitInACommentOnOneLineIsRefused() async {
    #expect(labelRefusal("") == "proptastic: a draw's name can't be empty: give .named(…) a label")
    #expect(
      labelRefusal("a */\u{202e}")
        == #"proptastic: a draw's name can't hold */, which would end a comment in the pin line: a */\u{202e}"#
    )
    #expect(
      labelRefusal("/*")
        == "proptastic: a draw's name can't hold /*, which would open a comment in the pin line: /*"
    )
    #expect(labelRefusal("a\nb") == #"proptastic: a draw's name is one line: "a\nb""#)
    #expect(labelRefusal("a\u{2028}") == #"proptastic: a draw's name is one line: "a\u{2028}""#)
    #expect(labelRefusal("amount in cents") == nil)
    let issues = await reported { reporting in
      await forAll(Digits(), Digits().named("")).check(reporting: reporting) { _, _ in }
    }
    #expect(issues == ["proptastic: a draw's name can't be empty: give .named(…) a label"])
    let empty = integers(UInt8.self).atLeast(2).atMost(1)
    #expect(refusal(of: empty.named("n")) == refusal(of: empty))
    #expect(refusal(of: empty.named("n")) != nil)
  }
}
