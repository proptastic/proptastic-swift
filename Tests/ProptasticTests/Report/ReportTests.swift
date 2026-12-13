import Foundation
import Testing

@testable import Proptastic

@Suite struct ReportTests {
  @Test func keysAlignOnTheColonAndTheCounterexampleKeepsTwoSpaces() {
    let facts = [
      Fact(key: "shrunk counterexample", value: "[0, 0]"),
      Fact(key: "pin it", value: ".example([0, 0])"),
      Fact(key: "rerun", value: "PROPTASTIC_SEED=0x5eed swift test"),
    ]
    #expect(
      block("sort() failed after 2 tries (seed 0x5eed)", facts: facts, warnings: [], width: 100)
        == """
        sort() failed after 2 tries (seed 0x5eed)
          shrunk counterexample: [0, 0]
                         pin it: .example([0, 0])
                          rerun: PROPTASTIC_SEED=0x5eed swift test
        """)
    #expect(block("header", facts: [], warnings: [], width: 100) == "header")
  }

  @Test func aNoteFollowsItsValueAsAComment() {
    let facts = [Fact(key: "counterexample", value: "Point(0, 1)", note: "Point(x, y)")]
    #expect(
      block("h", facts: facts, warnings: [], width: 100)
        == "h\n  counterexample: Point(0, 1)  // Point(x, y)")
    #expect(
      block("h", facts: facts, warnings: [], width: 20)
        == "h\n  counterexample:\n    Point(0, 1)\n    // Point(x, y)")
  }

  @Test func aValueOnSeveralLinesOrTooWideStacksEveryFact() {
    let facts = [
      Fact(key: "counterexample", value: "[\n    1,\n]"), Fact(key: "pin it", value: ".example(1)"),
    ]
    #expect(
      block("h", facts: facts, warnings: [], width: 100)
        == "h\n  counterexample:\n    [\n        1,\n    ]\n  pin it:\n    .example(1)")
    // Two spaces, the longest key, a colon and a space, then the value: 22 fits in 22.
    let short = [Fact(key: "counterexample", value: "1234"), Fact(key: "pin it", value: "1")]
    #expect(!stacks(short, width: 22))
    #expect(stacks(short, width: 21))
    let pin = [
      Fact(key: "counterexample", value: "1"), Fact(key: "pin it", value: "123456789012345"),
    ]
    #expect(!stacks(pin, width: 33))
    #expect(stacks(pin, width: 32))
    let wide = [
      Fact(key: "counterexample", value: "1"),
      Fact(key: "pin it", value: String(repeating: "\u{e9}", count: 15)),
    ]
    #expect(!stacks(wide, width: 33))
  }

  @Test func aLineForCopyingNeverStacksTheBlock() {
    let facts = [
      Fact(key: "counterexample", value: "1"),
      Fact(key: "rerun", value: String(repeating: "x", count: 200)),
    ]
    #expect(!stacks(facts, width: 100))
  }

  @Test func aWarningTakesNoPartInTheAlignment() {
    let facts = [Fact(key: "counterexample", value: "1")]
    #expect(
      block("h", facts: facts, warnings: ["one:\ntwo"], width: 100)
        == "h\n  counterexample: 1\n  ! one:\n    two")
  }

  @Test func theWidthIsColumnsAtLeastFortyElseAHundred() {
    #expect(lineWidth(columns: nil) == 100)
    #expect(lineWidth(columns: " 120 ") == 120)
    #expect(lineWidth(columns: "40") == 40)
    #expect(lineWidth(columns: "39") == 40)
    #expect(lineWidth(columns: "wide") == 100)
  }

  @Test func severalDrawsAreShownApartAndListedApartWhenTooWide() {
    let draws: [Spelled] = [.text("1"), .text("\"a\"")]
    #expect(counterexampleText(draws, width: 6) == "1, \"a\"")
    #expect(counterexampleText(draws, width: 5) == "1,\n\"a\"")
    let lines: [Spelled] = [.text("one\ntwo"), .text("1")]
    #expect(counterexampleText(lines, width: 100) == "one\ntwo,\n1")
  }

  @Test func tooWideTheFactsStackAndTheValuesBreakToFit() {
    let failure = Failure(
      message: "m", header: "h",
      input: Input(values: [(0..<4).map { 1_000_000_000_000 + $0 }, true], names: [nil, nil]),
      rerun: "PROPTASTIC_SEED=0x1 swift test")
    #expect(
      failure.rendered(width: 60) == """
        h
          counterexample:
            [
                1000000000000,
                1000000000001,
                1000000000002,
                1000000000003,
            ],
            true
          rerun:
            PROPTASTIC_SEED=0x1 swift test
        """)
    #expect(
      failure.facts(width: 200)[0].value
        == "[1000000000000, 1000000000001, 1000000000002, 1000000000003], true")
  }

  @Test func aWidePinBreaksAsSwiftFormatBreaksACall() {
    let failure = Failure(
      message: "m", header: "h",
      input: Input(values: [(0..<4).map { 1_000_000_000_000 + $0 }, true], names: [nil, nil]),
      seed: Seed(1))
    #expect(
      failure.facts(width: 60)[1].value == """
        .example(
            [
                1000000000000,
                1000000000001,
                1000000000002,
                1000000000003,
            ],
            true,
        )
        """)
  }

  @Test func aShrunkFlakyFailureSaysSoAndWarns() {
    let failure = Failure(
      message: "m", header: "h", input: Input(values: [5], names: [nil]), shrunk: true, flaky: true)
    #expect(
      failure.rendered(width: 100) == "h\n  shrunk counterexample: 5\n  ! "
        + flakyWarning.replacingOccurrences(of: "\n", with: "\n    "))
  }
}
