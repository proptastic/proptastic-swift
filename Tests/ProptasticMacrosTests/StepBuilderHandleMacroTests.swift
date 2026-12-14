import SwiftDiagnostics
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing

@testable import ProptasticMacrosPlugin

/// Whether `@StepBuilder` and `@Handle` on `source` expand to `expanded`, saying each of
/// `refused`, recording an issue where they don't.
func handles(
  _ source: String, to expanded: String, refused: [DiagnosticSpec] = [],
  sourceLocation: SourceLocation = #_sourceLocation
) {
  assertMacroExpansion(
    source, expandedSource: expanded, diagnostics: refused,
    macroSpecs: [
      "StepBuilder": MacroSpec(type: StepBuilderMacro.self),
      "Handle": MacroSpec(type: HandleMacro.self),
    ],
    failureHandler: { failure in
      Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
    })
}

/// A refusal of `@StepBuilder` or `@Handle` saying `message` at `line` and `column`.
func refusal(_ message: String, _ line: Int, _ column: Int) -> DiagnosticSpec {
  DiagnosticSpec(id: stepBuilderID, message: message, line: line, column: column)
}

@Suite struct StepBuilderHandleMacroTests {
  @Test func aMarkedStepKeepsWhatItReturnsAndDrawsWhatItLists() {
    handles(accountsSource, to: accountsExpanded)
  }

  @Test func eachMarkThatCantBeIsRefusedAtItsName() {
    handles(oddHandlesSource, to: oddHandlesExpanded, refused: oddHandlesRefusals)
  }

  @Test func aMarkOutsideAStepBuildersMethodIsRefused() {
    let outside = "@Handle marks a method of a @StepBuilder protocol"
    handles(
      "struct Bank {\n  @Handle(\"account\") func open() -> Int { 0 }\n}",
      to: "struct Bank {\n  func open() -> Int { 0 }\n}", refused: [refusal(outside, 2, 3)])
    handles(
      "protocol Bank {\n  @Handle(\"account\") func open() -> Int\n}",
      to: "protocol Bank {\n  func open() -> Int\n}", refused: [refusal(outside, 2, 3)])
    handles(
      "@StepBuilder\nprotocol Bank {\n  @Handle(\"account\") var total: Int { get }\n  func pay()\n}",
      to: markedPropertyExpanded, refused: [refusal(outside, 3, 3)])
  }
}
