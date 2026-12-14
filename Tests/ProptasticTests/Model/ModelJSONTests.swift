import Testing

@testable import Proptastic

private func whole(_ digits: String) -> ModelJSON { .whole(digits) }

private func read(_ line: String) throws -> ModelJSON { try ModelJSON.read(line) }

/// Whether the code's answer `code` allows what the model said, `model`, as a line.
private func allows(_ model: String, _ code: ModelJSON) throws -> Bool {
  code.allows(try read(model))
}

@Suite struct ModelJSONTests {
  @Test func aLineReadsWholeNumbersExactlyAtAnySize() throws {
    let huge = "123456789012345678901234567890123456789012345678901234567890"
    #expect(try read(huge) == whole(huge))
    #expect(try read("-0") == whole("0"))
    #expect(try read("007") == whole("7"))
    #expect(try read("-007") == whole("-7"))
    #expect(try read("000") == whole("0"))
    #expect(try read("1.5") == .float(1.5))
    #expect(try read("-2e3") == .float(-2000))
    #expect(try read("+4") == .float(4))
  }

  @Test func aLineReadsEveryKindOfValue() throws {
    let line = #" {"a": [1, true, false, null, "x"], "b": {}, "c": [], "d": -1.25} "#
    let listed: ModelJSON = .array([whole("1"), .bool(true), .bool(false), .null, .text("x")])
    let expected: ModelJSON = .object([
      .init("a", listed), .init("b", .object([])), .init("c", .array([])),
      .init("d", .float(-1.25)),
    ])
    #expect(try read(line) == expected)
    #expect(try read("{ }") == .object([]))
    #expect(try read(#"{ "a" : 1 , "b" : [ 2 , 3 ] }"#) == read(#"{"a":1,"b":[2,3]}"#))
    #expect(try read("[ ]") == .array([]))
    #expect(try read("\t[\n1\r]\u{c}") == .array([whole("1")]))
  }

  @Test func aLineReadsEscapesAndAnyCharacter() throws {
    #expect(try read(#""a\"b\\c\/d\ne\tf\rg\bh\fi""#) == .text("a\"b\\c/d\ne\tf\rg\u{8}h\u{c}i"))
    #expect(try read(#""\u00e9t\u00E9""#) == .text("été"))
    #expect(try read(#""\ud83d\ude00!""#) == .text("😀!"))
    #expect(try read(#""\ud83d""#) == .text("\u{fffd}"))
    #expect(try read(#""\ud83dx""#) == .text("\u{fffd}x"))
    #expect(try read(#""\ud83d\n""#) == .text("\u{fffd}\n"))
    #expect(try read(#""\ud83d\u0041""#) == .text("\u{fffd}A"))
    #expect(try read(#""\ude00\ud83d""#) == .text("\u{fffd}\u{fffd}"))
    #expect(try read(#""\ud83d\u00e9""#) == .text("\u{fffd}é"))
    #expect(try read(#""\u0041\ud83d\ude00""#) == .text("A\u{1f600}"))
    #expect(try read(#""\ud83d\ud83d\ude00""#) == .text("\u{fffd}\u{1f600}"))
    #expect(try read(#""\ud83dXYde00""#) == .text("\u{fffd}XYde00"))
    #expect(try read("\"日本\"") == .text("日本"))
  }

  @Test(arguments: [
    ("", "a value at 0 of "),
    ("[1,", "a value at 3 of [1,"),
    ("[1 2]", "']' at 3 of [1 2]"),
    (#"{"a" 1}"#, #"':' at 5 of {"a" 1}"#),
    (#"{"a":1"#, #"'}' at 6 of {"a":1"#),
    (#"{"a":}"#, #"a value at 5 of {"a":}"#),
    ("{1:2}", #"'"' at 1 of {1:2}"#),
    (#""open"#, #"'"' at 5 of "open"#),
    (#""a\"#, #"an escape at 3 of "a\"#),
    (#""\é""#, #"an escape at 2 of "\é""#),
    (#""\u12""#, #"four hex digits at 3 of "\u12""#),
    (#""\uzzzz""#, #"four hex digits at 3 of "\uzzzz""#),
    (#""\u0041"#, #"'"' at 7 of "\u0041"#),
    ("tru", "true at 0 of tru"),
    ("fals", "false at 0 of fals"),
    ("nul", "null at 0 of nul"),
    ("1 2", "the end of the line at 2 of 1 2"),
    ("-", "a value at 1 of -"),
  ])
  func aLineThatIsntJSONSaysWhere(line: String, expected: String) {
    #expect(throws: NotJSON(reason: "not JSON: expected " + expected)) { try read(line) }
  }

  @Test func aValueIsWrittenCompactlyOnTheLineAndSpacedForPeople() {
    let value: ModelJSON = .object([
      .init("a", .set([whole("1"), whole("2")])), .init("b", .text("x")), .init("c", .bool(false)),
    ])
    #expect(value.line == #"{"a":[1,2],"b":"x","c":false}"#)
    #expect(value.shown == #"{"a": [1, 2], "b": "x", "c": false}"#)
    #expect(ModelJSON.array([]).shown == "[]")
    #expect(ModelJSON.object([]).shown == "{}")
  }

  @Test func aStringEscapesWhatAReaderCouldntSee() throws {
    #expect(ModelJSON.text("a\"b\\c\nd\re\tf").line == #""a\"b\\c\nd\re\tf""#)
    #expect(ModelJSON.text("\u{0}\u{8}\u{202e}é").line == "\"\\u0000\\u0008\\u202eé\"")
    #expect(ModelJSON.text("\u{e0001}").line == #""\udb40\udc01""#)
    let round = "tab\there \u{202e} \"quoted\" 😀"
    #expect(try read(ModelJSON.text(round).line) == .text(round))
  }

  @Test func aMemberAndAValuesTextAndItems() throws {
    let object = try read(#"{"a":1,"b":"two","a":3}"#)
    #expect(object["a"] == whole("3"))
    #expect(object["b"]?.text == "two")
    #expect(object["c"] == nil)
    #expect(whole("1")["a"] == nil)
    #expect(whole("1").text == "1")
    #expect(try read("[1,2]").items == [whole("1"), whole("2")])
    #expect(ModelJSON.set([.null]).items == [.null])
    #expect(ModelJSON.text("x").items.isEmpty)
  }

  @Test func anAnswerIsTheSameWhenItsJSONIs() throws {
    let oneTwo: ModelJSON = .array([whole("1"), whole("2")])
    #expect(try allows("5", whole("5")))
    #expect(try !allows("5", whole("6")))
    #expect(try !allows("5", .float(5)))
    #expect(try allows("5.0", .float(5)))
    #expect(try !allows("5.5", .float(5)))
    #expect(try allows("true", .bool(true)))
    #expect(try allows("null", .null))
    #expect(try !allows("null", .bool(false)))
    #expect(try allows("[1,2]", oneTwo))
    #expect(try !allows("[2,1]", oneTwo))
    #expect(try !allows("[1,3]", oneTwo))
    #expect(try !allows("[1]", oneTwo))
    #expect(try !allows("[1,2,3]", oneTwo))
    #expect(try !allows("{}", oneTwo))
  }

  @Test func floatingPointAnswersAreTheSameAsJavasDoublesAre() {
    let nan = ModelJSON.float(Double.nan)
    #expect(nan.allows(ModelJSON.float(Double(bitPattern: Double.nan.bitPattern | 1))))
    #expect(!nan.allows(ModelJSON.float(1)))
    #expect(!ModelJSON.float(1.0).allows(nan))
    #expect(!ModelJSON.float(0.0).allows(ModelJSON.float(-0.0)))
    #expect(ModelJSON.float(-0.0).allows(ModelJSON.float(-0.0)))
  }

  @Test func aSetIsTheSameMembersInAnyOrderEachOnce() throws {
    let code: ModelJSON = .set([whole("1"), whole("2")])
    #expect(try allows("[2,1]", code))
    #expect(try allows("[1,2,1]", code))
    #expect(try !allows("[1]", code))
    #expect(try !allows("[1,2,3]", code))
    #expect(try !allows("{}", code))
    #expect(code.allows(.set([whole("2"), whole("1")])))
    #expect(try allows(#"{"s":[2,1]}"#, .object([.init("s", code)])))
  }

  @Test func anObjectIsTheSameMembersInAnyOrder() throws {
    let code: ModelJSON = .object([.init("a", whole("1")), .init("b", whole("2"))])
    #expect(try allows(#"{"b":2,"a":1}"#, code))
    #expect(try allows(#"{"a":1,"b":2,"a":1}"#, code))
    #expect(try !allows(#"{"a":1}"#, code))
    #expect(try !allows(#"{"a":1,"b":3}"#, code))
    #expect(try !allows(#"{"a":1,"b":2,"c":3}"#, code))
    #expect(try !allows(#"{"a":1,"c":2}"#, code))
    #expect(try !allows("[1,2]", code))
  }

  @Test(arguments: [
    (0.0, "0.0"), (-0.0, "-0.0"), (1, "1.0"), (100, "100.0"), (1234.5, "1234.5"),
    (0.001, "0.001"), (0.0001, "0.0001"), (0.00001, "1e-5"), (0.000015, "1.5e-5"),
    (1e15, "1000000000000000.0"), (1e16, "1e16"), (1.5e16, "1.5e16"), (-2.5e-7, "-2.5e-7"),
    (Double.leastNonzeroMagnitude, "5e-324"),
    (Double.greatestFiniteMagnitude, "1.7976931348623157e308"),
    (0.1, "0.1"), (0.00012, "0.00012"), (9.5e15, "9500000000000000.0"),
    (123_456_789.125, "123456789.125"),
  ])
  func floatingPointIsWrittenAsRustsDebugAndJavasDoubleWriteIt(value: Double, written: String) {
    #expect(ModelJSON.floating(value) == written)
  }
}
