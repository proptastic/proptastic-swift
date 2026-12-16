import SwiftDiagnostics
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing

@testable import ProptasticMacrosPlugin

/// Whether `@StepBuilder` on `source` expands to `expanded`, saying each of `refused`, recording
/// an issue where it doesn't.
func builds(
  _ source: String, to expanded: String, refused: [DiagnosticSpec] = [],
  sourceLocation: SourceLocation = #_sourceLocation
) {
  assertMacroExpansion(
    source, expandedSource: expanded, diagnostics: refused,
    macroSpecs: ["StepBuilder": MacroSpec(type: StepBuilderMacro.self)],
    failureHandler: { failure in
      Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
    })
}

@Suite struct StepBuilderMacroTests {
  @Test func aProtocolGetsTypedStepsAndPinsBesideIt() {
    builds(bankingSource, to: bankingExpanded)
  }

  @Test func theGeneratedNamesShadowNoneOfTheProtocols() {
    builds(shadowingSource, to: shadowingExpanded)
  }

  @Test func eachMethodThatCantBeAStepIsRefusedAtItsName() {
    builds(oddSource, to: oddExpanded, refused: oddRefusals)
  }

  @Test func whatIsntAProtocolOfStepsIsRefused() {
    let attribute = { (message: String) in [DiagnosticSpec(message: message, line: 1, column: 1)] }
    builds(
      "@StepBuilder\nstruct Bank {}", to: "struct Bank {}",
      refused: attribute("@StepBuilder goes on a protocol: its methods are the steps"))
    builds(
      "@StepBuilder\nprotocol Bank<Money> {\n  func pay()\n}",
      to: "protocol Bank<Money> {\n  func pay()\n}",
      refused: attribute(
        "@StepBuilder's protocol can't be generic: Bank's steps' arguments are typed"))
    builds(
      "@StepBuilder\nprotocol Bank {\n  static func open() -> Self\n  var total: Int { get }\n}",
      to: "protocol Bank {\n  static func open() -> Self\n  var total: Int { get }\n}",
      refused: attribute("Bank has no method that isn't static, so no step to take"))
  }

  @Test func aRefusalIsAnErrorOfProptastics() {
    #expect(StepRefused.genericStep.diagnosticID == stepBuilderID)
    #expect(StepRefused.genericStep.severity == .error)
  }
}
