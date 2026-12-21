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

  @Test func aCallChainedOverLinesIsReadFromItsReceiver() {
    // A helper method's `#line` is the line its call is on, the chain's last.
    let lines = [
      "    let place = fee",
      "      .map { fee in fee + 1 }",
      "      .located()",
      "    next()",
    ]
    #expect(SourceLine.statement(lines, 3) == "fee.map { fee in fee + 1 }.located()")
    #expect(SourceLine.statement(lines, 2) == "fee.map { fee in fee + 1 }.located()")
    // A closure over lines, and calls, subscripts, generics, `?` and `!` are the receiver's.
    let closure = ["  orders.filter { order in", "    order.open", "  }", "  .located()"]
    #expect(SourceLine.statement(closure, 4) == "orders.filter { order in order.open }.located()")
    let receiver = [#"  let n = Set<Int>(f(g[1], 2)).first?.words!"#, "    .located()"]
    #expect(
      SourceLine.statement(receiver, 2) == #"Set<Int>(f(g[1], 2)).first?.words!.located()"#)
  }

  @Test func aCallChainedOnNothingStartsWhereItIs() {
    // A line that ends with no receiver, an opening bracket or a comma, chains nothing on.
    #expect(SourceLine.statement(["  check {", "    .located()", "  }"], 2) == ".located()")
    #expect(SourceLine.statement(["  f(a,", "    .located())"], 2) == ".located()")
    // An unmatched bracket before the dot stops the reading back, as does the file's start.
    #expect(SourceLine.statement(["  x)", "  .located()"], 2) == ".located()")
    #expect(SourceLine.statement([".located()"], 1) == ".located()")
    // A line that doesn't start with a dot is read as it is.
    #expect(SourceLine.statement(["  fee", "  located()"], 2) == "located()")
    // A receiver may start the file, be a closure that does, or follow brackets or a space.
    #expect(SourceLine.statement(["fee", "  .located()"], 2) == "fee.located()")
    #expect(SourceLine.statement(["{ fee }", "  .located()"], 2) == "{ fee }.located()")
    #expect(SourceLine.statement(["  f(x) { y }", "  .located()"], 2) == "f(x) { y }.located()")
    #expect(SourceLine.statement(["  a = { y }", "  .located()"], 2) == "{ y }.located()")
    // A closure after another closure's brace starts at its own brace.
    #expect(SourceLine.statement(["  g { x } { y }", "  .located()"], 2) == "{ y }.located()")
    #expect(SourceLine.statement(["  f (x)", "  .located()"], 2) == "(x).located()")
    // A chain longer than the most lines is read back only that far.
    let long = ["start"] + Array(repeating: "  .step()", count: SourceLine.mostLines + 2)
    let said = SourceLine.statement(long, long.count) ?? ""
    #expect(said.hasPrefix("step().step()"))
    #expect(!said.contains("start"))
  }

  @Test func aHelperCalledAtTheEndOfAChainShowsTheWholeChain() {
    let fee: Int? = 1
    let line =
      fee
      .map { fee in fee + 1 }
      .located()
    let shown = SourceLine.at(path: #filePath, line: line, width: 200)
    #expect(shown == "↳ fee.map { fee in fee + 1 }.located()   SourceLineTests.swift:\(line)")
  }

  @Test func onlyAClosingSemicolonOrBracketGoes() {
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

extension Optional {
  /// The line this is called on, as a helper's `#line` says it.
  fileprivate func located(line: Int = #line) -> Int { line }
}
