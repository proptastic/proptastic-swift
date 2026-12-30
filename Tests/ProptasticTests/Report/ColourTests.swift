import Testing

@testable import Proptastic

/// `text` without its colour: what a reader without it sees.
func stripped(_ text: String) -> String {
  var out = ""
  var rest = Substring(text)
  while let start = rest.range(of: "\u{1b}[") {
    out += rest[..<start.lowerBound]
    let after = rest[start.upperBound...]
    rest = after.firstIndex(of: "m").map { after[after.index(after: $0)...] } ?? ""
  }
  return out + rest
}

/// `text` painted, and held to give `text` back once stripped.
func paint(_ text: String) -> String {
  let painted = Colour.painted(text)
  #expect(stripped(painted) == text)
  return painted
}

func red(_ text: String) -> String { Colour.code(Colour.red, text) }
func amber(_ text: String) -> String { Colour.code(Colour.amber, text) }
func cyan(_ text: String) -> String { Colour.code(Colour.cyan, text) }
func bold(_ text: String) -> String { Colour.code(Colour.bold, text) }
func dim(_ text: String) -> String { Colour.code(Colour.dim, text) }

@Suite struct ColourTests {
  @Test func aCodeWrapsItsTextAndResetsAndNothingStaysNothing() {
    #expect(Colour.code("1;31", "failed") == "\u{1b}[1;31mfailed\u{1b}[0m")
    #expect(Colour.code("1", "") == "")
    #expect(stripped("\u{1b}[2mpin it:\u{1b}[0m x") == "pin it: x")
    #expect(stripped("cut \u{1b}[2") == "cut ")
  }

  @Test func aFailuresHeaderNamesTheTestBoldFailedRedAndTheSeedCyan() {
    #expect(
      paint("sort() failed after 2 tries (seed 0x1ba2)")
        == "\(bold("sort()")) \(red("failed")) after 2 tries (seed \(cyan("0x1ba2")))")
    #expect(
      paint("p() failed: its coverage is incomplete after 6,400 tries (seed 0x5eed)")
        == "\(bold("p()")) \(red("failed")): its coverage is incomplete after 6,400 tries "
        + "(seed \(cyan("0x5eed")))")
    #expect(
      paint("p() covered too little in 400 tries (seed 0xab)")
        == "\(bold("p()")) covered too little in 400 tries (seed \(cyan("0xab")))")
    #expect(
      paint("p() failed on example 2 of 2")
        == "\(bold("p()")) \(red("failed")) on example 2 of 2")
    #expect(
      paint("p() failed on the replayed input")
        == "\(bold("p()")) \(red("failed")) on the replayed input")
  }

  @Test func aLineThatOnlyLooksLikeAHeaderIsLeft() {
    for line in [
      "1000 is too big", " p failed after 2 tries (seed 0x5)", "p failed after 2 tries (seed 0x)",
      "p failed after 2 tries (seed 0xfg)", "p failed after 2 tries (seed 5)",
      "p failed after 2 tries (seed 0x5", "p failed on its example", "p",
      "p failed on the replayed input too",
      "p failed (seed 0x５)", "p failed after 2 tries (seed 0x55",
    ] {
      #expect(paint(line) == line, "\(line)")
    }
    #expect(paint("p failedly ran (seed 0x5)") == "\(bold("p")) failedly ran (seed \(cyan("0x5")))")
    #expect(
      paint("p passed after 2 (seed 0x5)") == "\(bold("p")) passed after 2 (seed \(cyan("0x5")))")
  }

  @Test func eachFactsKeyIsDimAndItsValueAsTheKeySays() {
    let block = """
      sort() failed after 2 tries (seed 0x5)
        shrunk counterexample: [0, 0]
                fails for any: value 2 of 2
                       pin it: .example([0])
                        rerun: PROPTASTIC_SEED=0x5 swift test
        ! value 1 of 2 has no name: name its domain with .named("…")
      """
    let lines = paint(block).split(separator: "\n").map(String.init)
    #expect(lines[1] == "  \(dim("shrunk counterexample:")) \(bold("[0, 0]"))")
    #expect(lines[2] == "          \(dim("fails for any:")) \(bold("value 2 of 2"))")
    #expect(lines[3] == "                 \(dim("pin it:")) \(cyan(".example([0])"))")
    #expect(
      lines[4] == "                  \(dim("rerun:")) \(cyan("PROPTASTIC_SEED=0x5 swift test"))")
    #expect(
      lines[5] == "  \(amber(#"! value 1 of 2 has no name: name its domain with .named("…")"#))")
  }

  @Test func aFactNeedsItsIndentAndItsColon() {
    for line in [" pin it: x", "pin it: x", "  pin it x", "  pinned: x", "  left: 4"] {
      #expect(paint(line) == line, "\(line)")
    }
    #expect(paint("  counterexample: 4") == "  \(dim("counterexample:")) \(bold("4"))")
  }

  @Test func aCommentAfterAValueIsDim() {
    #expect(
      paint("  counterexample: Point(0, 1)  // Point(x, y)")
        == "  \(dim("counterexample:")) \(bold("Point(0, 1)"))\(dim("  // Point(x, y)"))")
  }

  @Test func stackedValuesArePaintedUnderTheirKeyUntilTheBlockEnds() {
    let block =
      "  pin it:\n    .example([\n        1,\n    ])\n    // typed pins\n  rerun:\n    swift test\n"
      + "  ! careful\n    still careful\n\n    not a value"
    let lines = paint(block).split(separator: "\n", omittingEmptySubsequences: false)
      .map(String.init)
    #expect(lines[0] == "  \(dim("pin it:"))")
    #expect(lines[1] == "    \(cyan(".example(["))")
    #expect(lines[2] == "        \(cyan("1,"))")
    #expect(lines[3] == "    \(cyan("])"))")
    #expect(lines[4] == "    \(dim("// typed pins"))")
    #expect(lines[6] == "    \(cyan("swift test"))")
    #expect(lines[7] == "  \(amber("! careful"))")
    #expect(lines[8] == "    \(amber("still careful"))")
    #expect(lines[9] == "")
    #expect(lines[10] == "    not a value")
  }

  @Test func aWarningIsAmberAtTheStartOrTwoIn() {
    #expect(paint("! a step passed 100") == amber("! a step passed 100"))
    #expect(paint("  ! flaky: it") == "  \(amber("! flaky: it"))")
    #expect(
      paint("  ! one\n    two\n  three") == "  \(amber("! one"))\n    \(amber("two"))\n  three")
    for line in ["   ! three in", "!no space", "  !"] {
      #expect(paint(line) == line, "\(line)")
    }
  }

  @Test func aBlankValueIsLeftAsItIs() {
    #expect(paint("  rerun:   ") == "  \(dim("rerun:"))   ")
  }

  @Test func alwaysAndNeverAreTheirOwnWord() {
    let everything = ["TERM": "xterm", "FORCE_COLOR": "1", "NO_COLOR": "1"]
    #expect(Colour.on(.always, environment: ["NO_COLOR": "1"], reading: true))
    #expect(!Colour.on(.never, environment: everything, reading: false))
  }

  /// S11: `NO_COLOR` unset and `TERM` set and not `dumb`, never whether stdout is a terminal.
  @Test func autoColoursWhereTermIsSetAndNothingSaysOtherwise() {
    #expect(Colour.on(.auto, environment: ["TERM": "xterm-256color"], reading: false))
    #expect(!Colour.on(.auto, environment: [:], reading: false))
    #expect(!Colour.on(.auto, environment: ["TERM": ""], reading: false))
    #expect(!Colour.on(.auto, environment: ["TERM": "dumb"], reading: false))
    #expect(!Colour.on(.auto, environment: ["TERM": "xterm", "NO_COLOR": "1"], reading: false))
    #expect(Colour.on(.auto, environment: ["TERM": "xterm", "NO_COLOR": ""], reading: false))
    #expect(!Colour.on(.auto, environment: ["TERM": "xterm"], reading: true))
  }

  @Test func forceColorDecidesWhereItIsSet() {
    #expect(Colour.on(.auto, environment: ["FORCE_COLOR": "1"], reading: false))
    #expect(!Colour.on(.auto, environment: ["FORCE_COLOR": "0", "TERM": "xterm"], reading: false))
    #expect(!Colour.on(.auto, environment: ["FORCE_COLOR": "False", "TERM": "x"], reading: false))
    #expect(!Colour.on(.auto, environment: ["FORCE_COLOR": "1", "TERM": "dumb"], reading: false))
    #expect(!Colour.on(.auto, environment: ["FORCE_COLOR": "1", "NO_COLOR": "1"], reading: false))
    #expect(!Colour.on(.auto, environment: ["FORCE_COLOR": "1"], reading: true))
  }

  @Test func theChecksOwnMessageIsLeftAsItIs() {
    let message = "Expectation failed: (xs → [1]).count == 0\n  left: 4\n"
    #expect(paint(message) == message)
  }
}
