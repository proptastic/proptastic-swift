import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticModels

/// A config naming its constants, `INIT` and `NEXT`.
private let config = "CONSTANTS\n    Orders = {A, B}\nINIT Init\nNEXT Next\n"

/// A desk's spec, its Next a bulleted list inside another, as people write them.
private let desk = #"""
  ---- MODULE Desk ----
  \* The desk, as designed: no history variable.
  VARIABLES position, status
  Init == position = 80 /\ status = [o \in Orders |-> "new"]
  Reserve(o) == status[o] = "new" /\ status' = [status EXCEPT ![o] = "approved"]
                /\ UNCHANGED position
  Execute(o) == status[o] = "approved" /\ position' = position + 15
                /\ status' = [status EXCEPT ![o] = "done"]
  Audit == UNCHANGED <<position, status>>
  Next == \/ \E o \in Orders : \/ Reserve(o)
                               \/ Execute(o)  (* a comment \/ Ignored(o) *)
          \/ Audit
  ====

  """#

/// The module `Followed` writes for `spec`, under `config`.
private func followed(_ spec: String, _ configured: String = config) throws -> FollowedModule {
  try FollowedModule(spec: spec, config: configured)
}

/// Why `Followed` refuses `spec`.
private func refused(_ spec: String, _ configured: String = config) -> String {
  do {
    _ = try FollowedModule(spec: spec, config: configured)
    return "followed"
  } catch {
    return error.reason
  }
}

/// A spec whose Next is `next`.
private func spec(_ next: String) -> String {
  "---- MODULE S ----\nVARIABLE x\nNext == \(next)\n====\n"
}

@Suite struct FollowedTests {
  @Test func eachActionRecordsItselfAndItsArguments() throws {
    let written = try followed(desk)
    #expect(written.added)
    #expect(written.name == "DeskFollowed")
    #expect(
      written.module
        == "---- MODULE DeskFollowed ----\n\\* Written by proptastic: spec Desk, as checked for a "
        + "stateful test.\nEXTENDS Desk\n\nVARIABLE last\n\nFollowedInit == Init /\\ last = "
        + "<<\"Init\">>\n\nFollowedNext == ((\\E o \\in Orders : ((Reserve(o) /\\ last' = "
        + "<<\"Reserve\", o>>) \\/ (Execute(o) /\\ last' = <<\"Execute\", o>>))) \\/ (Audit /\\ "
        + "last' = <<\"Audit\">>))\n====\n")
    #expect(
      written.config == "CONSTANTS\n    Orders = {A, B}\nINIT FollowedInit\nNEXT FollowedNext\n")
    #expect(written.actions == ["Reserve", "Execute", "Audit"])
  }

  @Test func theModulesForTheSpecsTheTestsFollowAreJavas() throws {
    let tla = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Fixtures/models/tla")
    let read = { (name: String) in
      try String(contentsOf: tla.appendingPathComponent(name), encoding: .utf8)
    }
    let reserve = try followed(try read("Reserve.tla"), try read("Reserve.cfg"))
    #expect(
      reserve.module
        == "---- MODULE ReserveFollowed ----\n\\* Written by proptastic: spec Reserve, as checked "
        + "for a stateful test.\nEXTENDS Reserve\n\nVARIABLE last\n\nFollowedInit == Init /\\ "
        + "last = <<\"Init\">>\n\nFollowedNext == (\\E o \\in Orders : ((Reserve(o) /\\ last' = "
        + "<<\"Reserve\", o>>) \\/ (Execute(o) /\\ last' = <<\"Execute\", o>>) \\/ (Crash(o) /\\ "
        + "last' = <<\"Crash\", o>>) \\/ (Expire(o) /\\ last' = <<\"Expire\", o>>)))\n====\n")
    #expect(
      reserve.config.hasSuffix(
        "INIT FollowedInit\nNEXT FollowedNext\nINVARIANT Within\nINVARIANT Accounted\n"))
    let counter = try followed(try read("Counter.tla"), try read("Counter.cfg"))
    #expect(
      counter.module.contains(
        "FollowedNext == ((Increment /\\ last' = <<\"Increment\">>) \\/ (Reset /\\ last' = "
          + "<<\"Reset\">>))\n"))
    #expect(counter.config == "CONSTANT Max = 8\nINIT FollowedInit\nNEXT FollowedNext\n")
  }

  @Test func theGraphsModuleStopsTLCPastTenThousandStates() throws {
    let graph = try followed(desk).graph
    #expect(graph.name == "DeskGraph")
    #expect(
      graph.module
        == "---- MODULE DeskGraph ----\n\\* Written by proptastic: spec Desk's graph, dumped only "
        + "up to 10,000 states.\nEXTENDS DeskFollowed\n\nFollowedTLC == INSTANCE TLC\n\n"
        + "FollowedStates == FollowedTLC!TLCGet(\"distinct\") <= 10000\n====\n")
    #expect(
      graph.config
        == "CONSTANTS\n    Orders = {A, B}\nINIT FollowedInit\nNEXT FollowedNext\nINVARIANT "
        + "FollowedStates\n")
    #expect(graph.added)
    #expect(graph.actions == ["Reserve", "Execute", "Audit"])
  }

  @Test func aSpecThatKeepsLastIsCheckedAsItIs() throws {
    let written = try followed(
      desk.replacing("VARIABLES position, status", with: "VARIABLES position, last, status"))
    #expect(!written.added)
    #expect(written.config == config)
    #expect(written.actions.isEmpty)
    #expect(
      written.module
        == "---- MODULE DeskFollowed ----\n\\* Written by proptastic: spec Desk, as checked for a "
        + "stateful test.\nEXTENDS Desk\n\n====\n")
    #expect(
      !(try followed(desk.replacing("VARIABLES position, status", with: "VARIABLE last")).added))
    #expect(
      refused(
        desk.replacing("VARIABLES position, status", with: "VARIABLES position, status\nlast == 1"))
        == "the spec uses `last` at line 4, a name proptastic adds")
    #expect(
      refused(desk.replacing("VARIABLES position, status", with: "VARIABLES position status last"))
        == "the spec uses `last` at line 3, a name proptastic adds")
    #expect(
      refused(desk.replacing("VARIABLES position, status", with: "VARIABLES position,"))
        == "followed")
  }

  @Test func aBulletEndsAtItsColumnNotAtTheEnd() throws {
    let written = try followed(
      "---- MODULE Two ----\nVARIABLE x\nInit == x = 0\nNext ==\n  \\/ \\E n \\in {1, 2} :\n"
        + "       \\/ Up(n)\n       \\/ Down(n)\n  \\/ Reset\n====\n")
    #expect(
      written.module.contains(
        "FollowedNext == ((\\E n \\in {1, 2} : ((Up(n) /\\ last' = <<\"Up\", n>>) \\/ (Down(n) "
          + "/\\ last' = <<\"Down\", n>>))) \\/ (Reset /\\ last' = <<\"Reset\">>))"))
  }

  @Test func bracketsCallsAndALoneActionAreRead() throws {
    #expect(
      try followed(spec("(A \\/ B(1, f[2])) \\/ C()")).module.contains(
        "FollowedNext == (((A /\\ last' = <<\"A\">>) \\/ (B(1, f[2]) /\\ last' = <<\"B\", 1, "
          + "f[2]>>)) \\/ (C /\\ last' = <<\"C\">>))"))
    let lone = try followed(spec("Step"))
    #expect(lone.module.contains("FollowedNext == (Step /\\ last' = <<\"Step\">>)\n"))
    #expect(lone.actions == ["Step"])
    #expect(try followed(spec("A \\/ A")).actions == ["A"])
    #expect(
      try followed(spec("\\E a \\in {<<1, 2>>} : \\E b \\in (S) : Go(a, b)")).module.contains(
        "FollowedNext == (\\E a \\in {<<1, 2>>} : (\\E b \\in (S) : (Go(a, b) /\\ last' = "
          + "<<\"Go\", a, b>>)))"))
  }

  @Test func aNextOfAnyOtherShapeIsRefusedSayingWhere() {
    #expect(
      refused(desk.replacing("\\/ Audit", with: "\\/ UNCHANGED position"))
        == "Next has `UNCHANGED` at line 12, where it can have only actions joined by \\/, each "
        + "perhaps under \\E")
    #expect(
      refused(desk.replacing("\\/ Audit", with: "\\/ Audit /\\ position > 0"))
        == "Next has `/\\` at line 12, where it can have only actions joined by \\/, each "
        + "perhaps under \\E")
  }

  @Test func aNextThatEndsEarlyOrHasWhatIsntAnActionIsRefused() {
    let shape = { (next: String) in refused("---- MODULE S ----\nNext == \(next)\n====\n") }
    #expect(shape("") == "Next ends where an action was expected")
    #expect(shape("A \\/") == "Next ends where an action was expected")
    #expect(shape("(A") == "Next ends early")
    #expect(shape("\\E x") == "Next ends early")
    #expect(
      shape("\\E : A")
        == "Next has `:` at line 2, where it can have only actions joined by \\/, each perhaps "
        + "under \\E")
    #expect(shape("A(1") == "Next ends early")
    #expect(shape("(A))").hasPrefix("Next has `)`"))
    #expect(shape("A B").hasPrefix("Next has `B` at line 2"))
    #expect(shape("\\E x \\in S :") == "Next ends where an action was expected")
    #expect(shape("1").hasPrefix("Next has `1` at line 2"))
    #expect(shape("(1)").hasPrefix("Next has `1` at line 2"))
    #expect(
      refused("---- MODULE S ----\nNext ==\n  \\/ A\n    B\n====\n").hasPrefix(
        "Next has `B` at line 4"))
    #expect(
      refused("---- MODULE S ----\nNext ==\n  \\/ A\n  B\n====\n").hasPrefix(
        "Next has `B` at line 4"))
  }

  @Test func anItemGoesOnOverLinesIndentedPastItsBullet() throws {
    #expect(
      try followed("---- MODULE S ----\nNext ==\n  \\/ A\n     \\/ B\n  \\/ C\n====\n").module
        .contains(
          "FollowedNext == (((A /\\ last' = <<\"A\">>) \\/ (B /\\ last' = <<\"B\">>)) \\/ (C /\\ "
            + "last' = <<\"C\">>))"))
    #expect(
      try followed(spec("\\E x \\in {y \\in S : y > 1} : Go(x)")).module.contains(
        "(\\E x \\in {y \\in S : y > 1} : (Go(x) /\\ last' = <<\"Go\", x>>))"))
    #expect(
      try followed("---- MODULE S ----\nNext ==\n  \\/ A\n  \\/ B \\/ C\n====\n").module.contains(
        "((A /\\ last' = <<\"A\">>) \\/ ((B /\\ last' = <<\"B\">>) \\/ (C /\\ last' = "
          + "<<\"C\">>)))"))
    #expect(
      try followed("---- MODULE S ----\nOther ==\n  Next == Wrong\nNext == Right\n====\n").module
        .contains("<<\"Right\">>"))
  }

  @Test func aConfigThatNamesASpecificationOrNoNextIsRefused() throws {
    #expect(
      refused(desk, "SPECIFICATION Spec\nINVARIANT Ok\n")
        == "the config names a SPECIFICATION: name its INIT and NEXT instead, which proptastic "
        + "can add a history variable to")
    #expect(refused(desk, "INIT Init\n") == "the config names no NEXT")
    #expect(refused(desk, "NEXT Next\n") == "the config names no INIT")
    let twice = try followed(desk, "INIT Other\nINIT Init\nNEXT Next \\* NEXT Gone\n")
    #expect(twice.module.contains("FollowedInit == Init /\\"))
    #expect(
      try followed(desk, "INIT My_Init\nNEXT Next\n").module.contains("FollowedInit == My_Init /\\")
    )
  }

  @Test func aDeclarationOrADefinitionEndsWhereTLAEndsIt() throws {
    #expect(
      refused("---- MODULE S ----\nVARIABLES a, \"x\", last\n")
        == "the spec uses `last` at line 2, a name proptastic adds")
    #expect(!(try followed("---- MODULE S ----\nNext == A\nVARIABLES a, last")).added)
    #expect(try followed("---- MODULE S ----\nNext == A\nVARIABLES a,").added)
    #expect(try followed("---- MODULE S ----\nNext == A\n----\n====\n").actions == ["A"])
    #expect(try followed("---- MODULE S ----\nNext == A\n\\/ B\n====\n").actions == ["A", "B"])
    #expect(refused(spec("(A \\/ )")) == "Next ends where an action was expected")
  }

  @Test func aNameProptasticAddsIsRefused() {
    #expect(
      refused(desk.replacing("Audit ==", with: "FollowedNext == TRUE\nAudit =="))
        == "the spec uses `FollowedNext` at line 9, a name proptastic adds")
    #expect(
      refused(desk.replacing("Audit ==", with: "TracedSteps == TRUE\nAudit ==")) != "followed")
  }

  @Test func aSpecWithoutAModuleOrNextIsRefused() {
    #expect(refused("VARIABLE x\n") == "the spec has no MODULE line")
    #expect(refused("MODULE\n") == "the spec has no MODULE line")
    #expect(refused("MODULE 1\n") == "the spec has no MODULE line")
    #expect(
      refused(desk.replacing("Next ==", with: "Step =="))
        == "the spec has no definition `Next ==` at the start of a line")
    #expect(refused(desk.replacing("Next ==", with: " Next ==")) != "followed")
    #expect(refused(desk.replacing("Next ==", with: "Next\n==")) != "followed")
    #expect(
      refused("---- MODULE S ----\nNext")
        == "the spec has no definition `Next ==` at the start of a line")
  }

  @Test func theConfigsInitAndNextAreRenamedOnce() {
    let renamed = FollowedModule.replaced(
      FollowedModule.replaced("INIT  Init\nNEXT\tNext\nINIT Again", "INIT", "FollowedInit"),
      "NEXT", "FollowedNext")
    #expect(renamed == "INIT  FollowedInit\nNEXT\tFollowedNext\nINIT Again")
    #expect(FollowedModule.replaced("XINIT Init", "INIT", "F") == "XINIT Init")
    #expect(FollowedModule.replaced("INITs", "INIT", "F") == "INITs")
    #expect(FollowedModule.replaced("INIT ", "INIT", "F") == "INIT ")
    #expect(FollowedModule.replaced("_INIT A INIT B", "INIT", "F") == "_INIT A INIT F")
    #expect(FollowedModule.replaced("INIT My_Init", "INIT", "F") == "INIT F")
    #expect(FollowedModule.replaced("INIT A.", "INIT", "F") == "INIT F.")
  }

  @Test func sourceIsTokensItsCommentsBlanked() {
    #expect(Tokens.uncommented("a (* b\nc *) d \\* e\nf") == "a     \n     d     \nf")
    #expect(Tokens.uncommented("(* open") == "(* open")
    #expect(Tokens.uncommented("(* a * b *)x") == "           x")
    #expect(Tokens.uncommented("\\* end") == "      ")
    #expect(Tokens.uncommented("(*) x") == "(*) x")
  }

  @Test func sourceIsTokensEachWhereItIs() {
    #expect(Tokens.of("٣ x").map(\.text) == ["٣", "x"])
    let texts = Tokens.of("A == \\E x \\in {1} : <<\"s\\\"\">> /\\ x' >= 12\n  é").map(\.text)
    #expect(
      texts == [
        "A", "==", "\\E", "x", "\\in", "{", "1", "}", ":", "<<", "\"s\\\"\"", ">>", "/\\", "x", "'",
        ">", "=", "12", "é",
      ])
    let tokens = Tokens.of("a\n  b c\n\"open")
    #expect(tokens.map(\.line) == [1, 2, 2, 3, 3])
    #expect(tokens.map(\.column) == [0, 2, 4, 0, 1])
    #expect(tokens.map(\.first) == [true, true, false, true, false])
    #expect(tokens[1].start == 4)
    #expect(tokens[1].end == 5)
    #expect(tokens[0].identifier && !tokens[3].identifier)
    #expect(Tokens.of("_x")[0].identifier)
    #expect(Tokens.of("_x")[0].text == "_x")
    #expect(Tokens.of("a1")[0].identifier)
    #expect(Tokens.of("\\ x")[0].text == "\\")
    #expect(!Tokens.of("1")[0].identifier)
  }
}
