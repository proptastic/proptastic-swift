import Foundation
import Testing

@testable import Proptastic

/// The line of the test an `XCTAssert…` failed on, read from its source (decision 191).
struct SourceLineTests {
  @Test func anAssertionInsideTheCheckIsReadFromItsXCT() {
    #expect(
      SourceLine.statement(
        ["    await forAll(ints).check { xs in XCTAssertEqual(sort(xs).count, xs.count) }"], 1)
        == "XCTAssertEqual(sort(xs).count, xs.count)")
    #expect(
      SourceLine.statement(["    XCTAssertTrue(xs.isEmpty)"], 1) == "XCTAssertTrue(xs.isEmpty)")
  }

  @Test func aStatementOverLinesIsJoinedUntilItsBracketsClose() {
    let lines = [
      "    XCTAssertEqual(",
      "      sort(xs).count,  // the same count",
      "      xs.count",
      "    )",
      "    next()",
    ]
    #expect(SourceLine.statement(lines, 1) == "XCTAssertEqual(sort(xs).count, xs.count)")
    #expect(SourceLine.statement(["a", "  .b()"], 1) == "a.b()")
    #expect(
      SourceLine.statement(["XCTAssertEqual(xs, [", "  1,", "  2", "])"], 1)
        == "XCTAssertEqual(xs, [1, 2])")
  }

  @Test func aClosingSemicolonAndUnopenedBracketsGo() {
    #expect(SourceLine.statement(["XCTAssertTrue(ok);"], 1) == "XCTAssertTrue(ok)")
    #expect(SourceLine.statement(["XCTAssertTrue(ok)), b"], 1) == "XCTAssertTrue(ok)), b")
  }

  @Test func aStatementLongerThanTheMostEndsInAnEllipsis() throws {
    let lines =
      ["XCTAssertTrue(all("] + Array(repeating: "  x,", count: SourceLine.mostLines + 2) + ["))"]
    let said = try #require(SourceLine.statement(lines, 1))
    #expect(said.hasPrefix("XCTAssertTrue(all(x, x,"))
    #expect(said.hasSuffix(" …"))
  }

  @Test func aStatementOfTheMostLinesIsReadWhole() {
    let most = ["x", "f("] + Array(repeating: "  x,", count: SourceLine.mostLines - 2) + [")"]
    #expect(SourceLine.statement(most, 2) == "f(x, x, x, x, x, x,)")
    let over = ["x", "f("] + Array(repeating: "  x,", count: SourceLine.mostLines - 1) + [")"]
    #expect(SourceLine.statement(over, 2) == "f(x, x, x, x, x, x, x, …")
  }

  @Test func bracketsInStringsAndCommentsCloseNothing() {
    #expect(SourceLine.depth(#"XCTAssertEqual(s, ")", "\")")"#) == 0)
    #expect(SourceLine.code("a(b) // c(d") == "a(b) ")
    #expect(SourceLine.code(#"a("// not")"#) == #"a("// not")"#)
    #expect(SourceLine.depth(#"f("unclosed"#) == 1)
    #expect(SourceLine.depth(#"f("ends in \"#) == 1)
    #expect(SourceLine.depth(#"f("\"(")"#) == 0)
  }

  @Test func aBlankOrMissingLineHasNone() {
    #expect(SourceLine.statement(["x", "   "], 2) == nil)
    #expect(SourceLine.statement(["x"], 3) == nil)
    #expect(SourceLine.statement(["x"], 0) == nil)
    #expect(SourceLine.statement([";"], 1) == nil)
  }

  @Test func theLineFitsTheWidthAndKeepsItsPlace() {
    #expect(
      SourceLine.laidOut("XCTAssertTrue(ok)", place: "SortTests.swift:20", width: 100)
        == "↳ XCTAssertTrue(ok)   SortTests.swift:20")
    let cut = SourceLine.laidOut(
      "XCTAssertEqual(aRatherLongName(xs), anotherLongName(ys))", place: "SortTests.swift:20",
      width: 48)
    #expect(cut == "↳ XCTAssertEqual(aRatherLo…   SortTests.swift:20")
    #expect(cut.count == 48)
    let fits = SourceLine.laidOut("XCTAssertTrue(ok)", place: "SortTests.swift:20", width: 40)
    #expect(fits == "↳ XCTAssertTrue(ok)   SortTests.swift:20")
    #expect(fits.count == 40)
  }

  @Test func aLineOfThisFileIsReadAndEscaped() throws {
    let line = #line + 1
    let shown = SourceLine.at(path: #filePath, line: line, width: 200)  // "\u{202e}"
    let expected = "↳ let shown = SourceLine.at(path: #filePath, line: line, width: 200)   "
    #expect(shown == expected + "SourceLineTests.swift:\(line)")
    #expect(Escaping.visible("a\u{202e}b") == "a\\u{202e}b")
  }

  @Test func aFileThatCantBeReadShowsNothing() {
    #expect(SourceLine.at(path: "/no/such/SortTests.swift", line: 1, width: 100) == nil)
    #expect(SourceLine.at(path: #filePath, line: 100_000, width: 100) == nil)
  }
}
