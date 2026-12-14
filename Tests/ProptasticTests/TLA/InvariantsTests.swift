import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// The spec fixtures' folder.
private let fixtures = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("Fixtures/models/tla")

/// Spec Reserve's invariants, checked by `tlc`, in a mutant's run when `mutant`.
private func reserve(tlc: TLC? = nil, mutant: Bool = false) -> Invariants {
  Invariants(
    SpecConfig(SpecFiles(name: "Reserve", directory: fixtures)), tlc: tlc, mutant: mutant)
}

/// A state of spec Reserve's, its position past the limit.
private let past: TLAState = [
  "position": .number("110"), "reserved": .number("0"),
  "status": .map([.init("A", .text("done")), .init("B", .text("new")), .init("C", .text("new"))]),
]

/// Spec `L`'s invariants, its module `module` and its config `config`.
private func spec(_ module: String, config: String) throws -> Invariants {
  let folder = scratch()
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try Data(module.utf8).write(to: folder.appendingPathComponent("L.tla"))
  try Data(config.utf8).write(to: folder.appendingPathComponent("L.cfg"))
  return Invariants(SpecConfig(SpecFiles(name: "L", directory: folder)), tlc: nil, mutant: false)
}

@Suite struct InvariantsTests {
  @Test func aSpecThatKeepsLastIsGivenTheStepsLast() throws {
    let invariants = try spec(
      "VARIABLES x, last, y\nOk == x + x <= Limit\nTrue == TRUE\n"
        + "Long == x <= 1000000000000000000000000000000000000000000000000000000000000\n"
        + "Sixty == 123456789012345678901234567890123456789012345678901234567890\n"
        + "Longer == 1234567890123456789012345678901234567890123456789012345678901\n",
      config: "CONSTANT Limit = 3\nINVARIANTS Ok True Long Sixty Longer Missing")
    #expect(
      try invariants.initial(
        ["x": .number("1"), "y": .number("2")], variables: ["last", "x", "y"], last: "<<\"A\">>"
      )
      .map { "\($0.name) = \($0.value)" } == ["last = <<\"A\">>", "x = 1", "y = 2"])
    #expect(throws: NotTLA(reason: "the steps don't name y, which TLC needs")) {
      try invariants.initial(["x": .number("1")], variables: ["last", "x", "y"], last: "")
    }
    #expect(
      invariants.kept([:], ["x": .number("1")]) == [
        "  breaks  invariant Ok: x + x <= Limit, with x = 1, Limit = 3",
        "  breaks  invariant True: TRUE",
        "  breaks  invariant Long: with x = 1",
        "  breaks  invariant Sixty: 123456789012345678901234567890123456789012345678901234567890",
        "  breaks  invariant Longer", "  breaks  invariant Missing",
      ])
    #expect(!invariants.module("LHolds", []).contains("CONSTANTS"))
  }

  @Test func onlyALineThatIsAnInvariantsValueIsRead() {
    let invariants = reserve()
    #expect(throws: TLCFailure.self) {
      try invariants.printed("ab\"Within\", TRUE>>\n<<\"Accounted\", TRUE>>")
    }
    #expect(throws: TLCFailure.self) {
      try invariants.printed("<<\"Within\", TRUEab\n<<\"Accounted\", TRUE>>")
    }
    #expect(throws: TLCFailure.self) {
      try invariants.printed("<<\"Within TRUE>>\n<<\"Accounted\", TRUE>>")
    }
  }

  @Test func whatTLCPrintedSaysWhichAreKeptAndWhichBroken() throws {
    let invariants = reserve()
    let holds = try invariants.printed(
      "Starting...\n<<\"Within\", FALSE>>\n<<\"Accounted\", TRUE>>\n<<\"Other\", 3>>\n")
    #expect(holds == ["Within": false, "Accounted": true])
    #expect(
      invariants.kept(holds, past) == [
        "  breaks  invariant Within: position <= Limit, with position = 110, Limit = 100",
        "  keeps   invariant Accounted",
      ])
    #expect(
      invariants.kept(["Within": true, "Accounted": true], past) == [
        "  keeps   invariants Within, Accounted"
      ])
    let broken = invariants.kept([:], past)
    #expect(broken.count == 2)
    #expect(
      broken[1]
        == "  breaks  invariant Accounted: with Orders = {A, B, C}, status = {A=done, B=new, "
        + "C=new}, reserved = 0, Quantity = 15")
  }

  @Test func whatTLCPrintedWithoutEveryInvariantIsItsError() {
    let invariants = reserve()
    #expect(throws: TLCFailure(reason: "Unknown operator: `Within'.")) {
      try invariants.printed("<<\"Accounted\", TRUE>>\n  Unknown operator: `Within'.\n")
    }
    #expect(throws: TLCFailure(reason: "nothing of them")) {
      try invariants.printed("<<\"Within\", TRUE>>\n<<\"Accounted\", 3>>")
    }
    #expect(
      TLC.error("*** Errors: 1\n\n  line 3: oops\n  more\n  rest", otherwise: "")
        == "line 3: oops: more")
    #expect(TLC.error("Error: no\nAttempted x", otherwise: "") == "Error: no")
    #expect(TLC.error("Attempted to apply", otherwise: "") == "Attempted to apply")
  }

  @Test func theStateTLCStartsFromIsTheCodesWithTheStepsLastWhenTheSpecDeclaresIt() throws {
    let invariants = reserve()
    let initial = try invariants.initial(
      past, variables: ["last", "position", "reserved", "status"], last: "<<\"Reserve\", A>>")
    #expect(
      initial.map { "\($0.name) = \($0.value)" } == [
        "position = 110", "reserved = 0", #"status = (A :> "done" @@ B :> "new" @@ C :> "new")"#,
      ])
    #expect(throws: NotTLA(reason: "the steps don't name position, status, which TLC needs")) {
      try invariants.initial(
        ["reserved": .number("0")], variables: ["position", "reserved", "status"], last: "")
    }
  }

  @Test func withoutTLCOrInAMutantsRunTheyArentChecked() {
    let variables = ["last", "position", "reserved", "status"]
    #expect(
      reserve().said(past, variables: variables, last: "")
        == ["  invariants Within, Accounted not checked: set PROPTASTIC_TLC to TLC's tla2tools.jar"]
    )
    #expect(reserve(mutant: true).said(past, variables: variables, last: "").isEmpty)
    #expect(
      reserve().said(["position": .other("1.5")], variables: variables, last: "")
        == ["  invariants Within, Accounted not checked: TLA+ has no value 1.5"])
    let counter = Invariants(
      SpecConfig(SpecFiles(name: "Counter", directory: fixtures)), tlc: nil, mutant: false)
    #expect(counter.said(past, variables: variables, last: "").isEmpty)
  }

  @Test func aDefinitionIsItsBodyOnOneLine() {
    let sources = "Fits(p) == p\nWithin ==\n  position\n\n   <= Limit\nNext == 1\nShort== 2"
    #expect(Invariants.definition(in: sources, of: "Within") == "position <= Limit")
    #expect(Invariants.definition(in: sources, of: "Short") == "2")
    #expect(Invariants.definition(in: sources, of: "Fits") == nil)
    #expect(Invariants.definition(in: "Within\nWithin == x", of: "Within") == "x")
    #expect(Invariants.unquoted(#"a "b \" c" d "e"#) == "a  d ")
  }

  @Test func aLongDefinitionShowsOnlyTheValuesItNames() {
    let invariants = reserve()
    let lines = invariants.kept(["Within": true], past)
    #expect(lines[0].hasPrefix("  breaks  invariant Accounted: with Orders = {A, B, C}, "))
  }
}

@Suite struct JavaTests {
  @Test func javaIsJavaHomesElseThePathsElseJavaItself() throws {
    let folder = scratch()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let java = folder.appendingPathComponent("java")
    try Data().write(to: java)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: java.path)
    #expect(TLC.java(["JAVA_HOME": "/jdk"]).path == "/jdk/bin/java")
    #expect(TLC.java(["JAVA_HOME": " ", "PATH": "/nowhere:" + folder.path]).path == java.path)
    #expect(TLC.java(["PATH": "/nowhere"]).lastPathComponent == "java")
  }
}
