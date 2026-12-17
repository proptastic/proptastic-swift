import Foundation
import Testing

@testable import Proptastic

@Suite struct ModelTests {
  @Test func aCommandIsItsExecutableAndItsArguments() {
    let model = command("python3", "models/desk.py")
    #expect(model.program == .command(executable: "python3", arguments: ["models/desk.py"]))
    #expect(command("./desk").program == .command(executable: "./desk", arguments: []))
  }

  @Test func aLeanModelByNameIsTheProgramLakeNamesForIt() {
    #expect(
      lean("TradingDesk").program
        == .lean(project: nil, executable: "trading-desk", name: "TradingDesk"))
    #expect(
      lean("lean", "banking").program
        == .lean(project: "lean", executable: "banking", name: "banking"))
  }

  @Test(arguments: [
    ("Trading", "trading"), ("TradingDesk", "trading-desk"), ("Desk2Book", "desk2-book"),
    ("HTTPServer", "httpserver"), ("lower", "lower"), ("A_B", "a_b"), ("ÉtéDesk", "Étédesk"),
  ])
  func lakeNamesAProgramWithAHyphenWhereLowerCaseMeetsACapital(name: String, program: String) {
    #expect(Model.executable(for: name) == program)
  }

  @Test func aModelsFirstLineNamesItItsOutcomesWhatItProvedAndItsVersion() throws {
    let hello = try Hello(leapHello)
    #expect(hello.name == "LeapYear")
    let outcomes = [
      ModelOutcome(name: "leap", about: "divisible by 4"), ModelOutcome(name: "common", about: nil),
    ]
    #expect(hello.outcomes == outcomes)
    #expect(hello.proved == ["leap_iff"])
    #expect(hello.version == "1.2.0")
  }

  @Test func aFirstLineMayLeaveOutAllButTheModel() throws {
    let bare = try Hello(#"{"model":"Bare","version":null}"#)
    #expect(bare.name == "Bare")
    #expect(bare.outcomes.isEmpty && bare.proved.isEmpty && bare.version == nil)
    let unnamed = try Hello(#"{"outcomes":[{"about":null}],"version":2}"#)
    #expect(unnamed.name == "null")
    #expect(unnamed.outcomes == [ModelOutcome(name: "", about: nil)])
    #expect(unnamed.version == "2")
  }

  @Test func aFirstLineThatIsntAnObjectIsRefused() {
    let said = "the model's first line, naming the model and its outcomes, isn't a JSON object: "
    #expect(throws: ModelFailure(description: said + "[1]")) { try Hello("[1]") }
    #expect(throws: ModelFailure(description: said + "hello")) { try Hello("hello") }
  }

  @Test func aModelIsAskedWithALineOfValuesAndAnswersWithOne() throws {
    let lines = ScriptedModel(leapHello, answering: leapAnswer)
    let session = try ModelSession(kind: "command", over: lines)
    #expect(session.kind == "command")
    #expect(session.named == "model LeapYear 1.2.0")
    let answer = try session.ask(.array([.whole("2024")]))
    #expect(lines.sent == ["[2024]"])
    #expect(answer == ModelAnswer(outcome: "leap", answer: .bool(true)))
    session.close()
    #expect(lines.closed)
  }

  @Test func anAnswerWithNoOutcomeOrAnswerIsEmptyAndNull() throws {
    let session = try ModelSession(kind: "command", over: ScriptedModel(leapHello) { _ in "{}" })
    #expect(try session.ask(.null) == ModelAnswer(outcome: "", answer: .null))
  }

  @Test func aModelWithoutAVersionIsNamedWithoutOne() throws {
    let session = try ModelSession(kind: "command", over: ScriptedModel(#"{"model":"Desk"}"#))
    #expect(session.version == nil)
    #expect(session.named == "model Desk")
  }

  /// What asking `LeapYear` fails with when it then says `answer`.
  private func refused(_ answer: String?, refusing: Bool = false) throws -> ModelFailure? {
    let lines = ScriptedModel(leapHello) { _ in answer }
    lines.refusing = refusing
    let session = try ModelSession(kind: "command", over: lines)
    do throws(ModelFailure) {
      _ = try session.ask(.null)
      return nil
    } catch {
      return error
    }
  }

  @Test func whatGoesWrongWithAModelsAnswerSaysWhich() throws {
    let error = #"{"error":"ArithmeticException: / by zero"}"#
    #expect(
      try refused(error)?.description
        == "the model LeapYear said: ArithmeticException: / by zero")
    #expect(try refused(nil)?.description == "the model LeapYear stopped without a word")
    #expect(
      try refused("leap")?.description == "the model's an answer isn't a JSON object: leap")
    #expect(
      try refused("{}", refusing: true)?.description == "the model LeapYear stopped (Broken pipe)")
  }

  @Test func aModelThatStoppedOrSaidNoFirstLineStopsTheProperty() {
    let silent = ScriptedModel(nil)
    #expect(throws: ModelFailure(description: "proptastic: the model stopped without a word")) {
      try ModelSession(kind: "command", over: silent)
    }
    #expect(silent.closed)
    let garbled = ScriptedModel("not json")
    let said =
      "proptastic: the model's first line, naming the model and its outcomes, isn't a JSON "
      + "object: not json"
    #expect(throws: ModelFailure(description: said)) {
      try ModelSession(kind: "command", over: garbled)
    }
    #expect(garbled.closed)
  }
}
