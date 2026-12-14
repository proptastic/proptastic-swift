import Foundation
import Testing

@testable import Proptastic

/// TLC's text `text`, read; `.other` with why when it isn't a value.
private func read(_ text: String) -> TLA {
  do {
    return try TLA.read(text)
  } catch {
    return .other(error.reason)
  }
}

/// `value` as the code gives it, through its `Encodable`, inside a variable's state.
private func code(_ value: some Encodable) throws -> TLA {
  try #require(try TLA.state(of: ["v": value])["v"])
}

/// An order's status, an enum as `Codable` writes it.
private enum SpecStatus: Codable {
  case new
  case held(Int)
  case moved(from: Int, to: Int)
}

/// An enum that writes itself as an object of two members.
private enum SpecPair: Encodable {
  case both

  private enum Keys: CodingKey { case first, second }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: Keys.self)
    try container.encode(1, forKey: .first)
    try container.encode(2, forKey: .second)
  }
}

/// A state that writes its variable twice.
private struct SpecTwice: Encodable {
  private enum Keys: CodingKey { case i }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: Keys.self)
    try container.encode(1, forKey: .i)
    try container.encode(2, forKey: .i)
  }
}

/// An order of the test's own, saying its TLA+ value itself.
private struct SpecOrder: Encodable, TLAValue {
  let id: Int
  var tla: String { "[id |-> \(id), held |-> {}, open |-> TRUE, kept |-> {<<\"s\">>}]" }
}

@Suite struct TLATests {
  @Test func tlcsValuesAreReadAsData() {
    #expect(read("-3") == .number("-3"))
    #expect(read(" TRUE ") == .bool(true))
    #expect(read("FALSE") == .bool(false))
    #expect(read("A") == .text("A"))
    #expect(read("a-b_1") == .text("a-b_1"))
    #expect(read(#""say \"hi\"""#) == .text("say \"hi\""))
    #expect(read(#"<<"Reserve", A>>"#) == .seq([.text("Reserve"), .text("A")]))
    #expect(read("<< >>") == .seq([]))
    #expect(read("{}") == .set([]))
    #expect(read("{1, 2}") == .set([.number("1"), .number("2")]))
    #expect(read("(3)") == .number("3"))
    #expect(read("\"é→\"") == .text("é→"))
  }

  @Test func aFunctionAndARecordAreTheirKeysTextSorted() {
    #expect(
      read(#"(B :> "new" @@ A :> "done" @@ 2 :> TRUE)"#)
        == .map([.init("2", .bool(true)), .init("A", .text("done")), .init("B", .text("new"))]))
    #expect(
      read("[b |-> 1, a |-> <<>>]") == .map([.init("a", .seq([])), .init("b", .number("1"))]))
    #expect(read("[ ]") == .map([]))
    #expect(read("(<<1, 2>> :> 3)") == .map([.init("[1, 2]", .number("3"))]))
    #expect(
      TLA.sorted([.init("a", .number("1")), .init("a", .number("2"))])
        == .map([.init("a", .number("2"))]))
  }

  @Test func whatIsntAValueSaysWhere() {
    #expect(read("<<1 2>>") == .other("not a TLA+ value: expected '>>' at 4 of <<1 2>>"))
    #expect(read("1 2") == .other("not a TLA+ value: expected the end at 2 of 1 2"))
    #expect(read("") == .other("not a TLA+ value: expected a value at 0 of "))
    #expect(read("\"open") == .other("not a TLA+ value: expected '\"' at 5 of \"open"))
    #expect(read("[a = 1]") == .other("not a TLA+ value: expected '|->' at 3 of [a = 1]"))
    #expect(read("(a :> 1 b)") == .other("not a TLA+ value: expected ')' at 8 of (a :> 1 b)"))
    #expect(read("[a |-> 1 b]") == .other("not a TLA+ value: expected ']' at 9 of [a |-> 1 b]"))
    #expect(read("{1") == .other("not a TLA+ value: expected '}' at 2 of {1"))
    #expect(read("\"a\\") == .other("not a TLA+ value: expected '\"' at 3 of \"a\\"))
    #expect(read("é 1") == .other("not a TLA+ value: expected the end at 3 of é 1"))
    #expect(read("(") == .other("not a TLA+ value: expected a value at 1 of ("))
    #expect(read("(a b") == .other("not a TLA+ value: expected ')' at 3 of (a b"))
    #expect(read("(a :> )") == .other("not a TLA+ value: expected a value at 6 of (a :> )"))
    #expect(read("[ |-> 1]") == .other("not a TLA+ value: expected a value at 2 of [ |-> 1]"))
    #expect(read("[a |-> ]") == .other("not a TLA+ value: expected a value at 7 of [a |-> ]"))
  }

  @Test func theCodesValuesAreCodables() throws {
    #expect(try code(7 as UInt64) == .number("7"))
    #expect(try code("approved") == .text("approved"))
    #expect(try code(true) == .bool(true))
    #expect(try code(SpecStatus.new) == .text("new"))
    #expect(try code(SpecStatus.held(3)) == .number("3"))
    #expect(
      try code(SpecStatus.moved(from: 1, to: 2))
        == .map([.init("from", .number("1")), .init("to", .number("2"))]))
    #expect(try code([1 as UInt8]) == .seq([.number("1")]))
    #expect(try code(Set([1 as UInt8])) == .set([.number("1")]))
    #expect(
      try code(["b": 1, "a": 2]) == .map([.init("a", .number("2")), .init("b", .number("1"))]))
    #expect(try code(nil as UInt8?) == .other("null"))
    #expect(try code(1.5) == .other("1.5"))
    let order = TLA.map([
      .init("held", .set([])), .init("id", .number("4")),
      .init("kept", .set([.seq([.text("s")])])), .init("open", .bool(true)),
    ])
    #expect(try code(SpecOrder(id: 4)) == order)
    #expect(try code([SpecOrder(id: 4)]) == .seq([order]))
  }

  @Test func aStateIsAStructOrAMapWrittenWithoutATag() throws {
    struct Counted: Encodable {
      let i: Int
      let status: SpecStatus
    }
    #expect(
      try TLA.state(of: Counted(i: 1, status: .held(2))) == [
        "i": .number("1"), "status": .number("2"),
      ])
    #expect(
      throws: NotTLA(
        reason:
          "spec(…)'s variables are a struct or a map of each variable's value, and they gave [1]")
    ) {
      try TLA.state(of: [1])
    }
    // Outside a spec, a `TLAValue` is as `Codable` writes it, and an enum's case tagged.
    #expect(try ModelJSON.written(SpecOrder(id: 4)) == .object([.init("id", .whole("4"))]))
    #expect(try ModelJSON.written(SpecStatus.held(3)) == .object([.init("held", .whole("3"))]))
    // An enum that writes itself as an object of several members is that object.
    #expect(
      try code(SpecPair.both)
        == .map([.init("first", .number("1")), .init("second", .number("2"))]))
  }

  @Test func aVariableWrittenTwiceIsItsLast() throws {
    #expect(try TLA.state(of: SpecTwice()) == ["i": .number("2")])
  }

  @Test func aValueThatCantBeWrittenSaysWhy() {
    struct Unreadable: Encodable, TLAValue {
      var tla: String { "<<" }
    }
    #expect(throws: NotTLA(reason: "not a TLA+ value: expected a value at 2 of <<")) {
      try TLA.state(of: ["v": Unreadable()])
    }
    struct Refusing: Encodable {
      func encode(to encoder: any Encoder) throws { throw NotWritten(reason: "no") }
    }
    #expect(
      throws: NotTLA(reason: "spec(…)'s variables couldn't be written: NotWritten(reason: \"no\")")
    ) {
      try TLA.state(of: ["v": Refusing()])
    }
  }

  @Test func aValueIsShownPlainly() {
    let shown = read(#"[s |-> {1, 2}, t |-> <<a, TRUE>>, u |-> (A :> B)]"#)
    #expect(shown.plainly == "{s=[1, 2], t=[a, true], u={A=B}}")
    #expect(TLA.other("null").plainly == "null")
    #expect(
      TLA.variables(["status": read("(A :> 1)"), "position": .number("80")])
        == "position = 80, status = {A=1}")
  }

  @Test func aSpecsSetIsAnArrayOfItsMembersEachOnceInAnyOrder() throws {
    let set = read("{1, 2}")
    #expect(TLA.allows(set, try code([2, 1])))
    #expect(TLA.allows(set, try code(Set([1, 2]))))
    #expect(!TLA.allows(set, try code([1, 1])))
    #expect(!TLA.allows(set, try code([1, 1, 2])))
    #expect(!TLA.allows(set, try code([1, 3])))
    #expect(!TLA.allows(set, try code([3, 1])))
    #expect(!TLA.allows(set, try code([1])))
    #expect(!TLA.allows(set, try code(1)))
    #expect(!TLA.allows(read("{1, 1}"), try code([1, 2])))
  }

  @Test func aSequenceIsAnArrayInOrderAndAFunctionAnObject() throws {
    let sequence = read("<<1, 2>>")
    #expect(TLA.allows(sequence, try code([1, 2])))
    #expect(!TLA.allows(sequence, try code([2, 1])))
    #expect(!TLA.allows(sequence, try code([1])))
    #expect(!TLA.allows(sequence, try code(Set([1, 2]))))
    let function = read("(A :> 1 @@ B :> 2)")
    #expect(TLA.allows(function, try code(["A": 1, "B": 2])))
    #expect(!TLA.allows(function, try code(["A": 1, "C": 2])))
    #expect(!TLA.allows(function, try code(["A": 1])))
    #expect(!TLA.allows(function, try code(["A": 1, "B": 3])))
    let none = read("<<>>")
    #expect(TLA.allows(none, try code([String: Int]())))
    #expect(TLA.allows(.map([]), try code([Int]())))
    #expect(!TLA.allows(none, try code(["A": 1])))
    #expect(!TLA.allows(function, try code([Int]())))
  }

  @Test func aNumberAStringAndABooleanAreThemselves() throws {
    #expect(TLA.allows(.number("3"), try code(3)))
    #expect(!TLA.allows(.number("3"), try code(4)))
    #expect(TLA.allows(.text("A"), try code("A")))
    #expect(!TLA.allows(.text("A"), try code("B")))
    #expect(TLA.allows(.bool(true), try code(true)))
    #expect(!TLA.allows(.bool(true), try code("TRUE")))
    #expect(!TLA.allows(.other("null"), .other("null")))
  }

  @Test func aStateIsTheSpecsInTheVariablesTheCodeNames() {
    let spec: TLAState = ["i": .number("1"), "last": .seq([])]
    #expect(TLA.isState(spec, ["i": .number("1")]))
    #expect(!TLA.isState(spec, ["i": .number("2")]))
    #expect(!TLA.isState(spec, ["j": .number("1")]))
    #expect(TLA.isState(spec, [:]))
  }

  @Test func whatDiffersGoesDownToTheValueThatDoes() {
    let spec: TLAState = [
      "reserved": .number("15"), "status": read(#"(A :> "approved" @@ B :> "rejected")"#),
      "queue": read("<<1, 2>>"), "held": read("{1}"),
    ]
    let did: TLAState = [
      "reserved": .number("30"), "status": read(#"(A :> "approved" @@ B :> "approved")"#),
      "queue": read("<<1, 3>>"), "held": read("<<1>>"), "new": .number("1"),
    ]
    #expect(
      TLA.differences(from: spec, to: did) == [
        "new null → 1", "queue[2] 2 → 3", "reserved 15 → 30", "status[B] rejected → approved",
      ])
    let keys: TLAState = ["status": read("(A :> 1)")]
    #expect(
      TLA.differences(from: keys, to: ["status": read("(B :> 1)")]) == ["status {A=1} → {B=1}"])
    #expect(
      TLA.differences(from: spec, to: ["queue": read("<<1, 2, 3>>")]) == [
        "queue [1, 2] → [1, 2, 3]"
      ])
    let more: TLAState = ["f": read("(A :> 1 @@ B :> 2)")]
    let less: TLAState = ["f": read("(A :> 1)")]
    #expect(TLA.differences(from: more, to: less) == ["f {A=1, B=2} → {A=1}"])
    #expect(TLA.differences(from: less, to: more) == ["f {A=1} → {A=1, B=2}"])
  }

  @Test func aValueIsWrittenBackAsTLA() throws {
    let models = ["A", "B"]
    let written = { (value: TLA) in (try? value.written(models: models)) ?? "refused" }
    #expect(written(.bool(true)) == "TRUE")
    #expect(written(.bool(false)) == "FALSE")
    #expect(written(.number("-4")) == "-4")
    #expect(written(.text("A")) == "A")
    #expect(written(.text("C")) == "\"C\"")
    #expect(written(.text("say \"\\\"")) == #""say \"\\\"""#)
    #expect(written(read("{1, 2}")) == "{1, 2}")
    #expect(written(read("<<1, 2>>")) == "<<1, 2>>")
    #expect(written(.map([])) == "[key \\in {} |-> 0]")
    #expect(
      written(read(#"(A :> "new" @@ 2 :> <<>> @@ c :> {})"#))
        == #"(2 :> <<>> @@ A :> "new" @@ "c" :> {})"#)
    #expect(throws: NotTLA(reason: "TLA+ has no value null")) {
      try TLA.map([.init("A", .other("null"))]).written(models: models)
    }
    #expect(written(.seq([.other("1.5")])) == "refused")
    #expect(written(.set([.other("1.5")])) == "refused")
    #expect(!TLA.whole("-"))
    #expect(!TLA.whole("1a"))
    #expect(TLA.whole("-12"))
  }
}
