import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing

@testable import ProptasticMacrosPlugin

/// Whether `@Arbitrary` on `source` expands to `expanded`, or says `refused`, recording an issue
/// where it doesn't.
func expands(
  _ source: String, to expanded: String, refused: String? = nil, conforming: Bool = true,
  sourceLocation: SourceLocation = #_sourceLocation
) {
  let diagnostics = refused.map { message in [DiagnosticSpec(message: message, line: 1, column: 1)]
  }
  assertMacroExpansion(
    source, expandedSource: expanded, diagnostics: diagnostics ?? [],
    macroSpecs: [
      "Arbitrary": MacroSpec(
        type: ArbitraryMacro.self, conformances: conforming ? ["Arbitrary"] : [])
    ],
    failureHandler: { failure in
      Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
    })
}

@Suite struct ArbitraryMacroTests {
  @Test func aStructIsDrawnFieldByFieldByKeyPath() {
    expands(tradeSource, to: tradeExpanded)
  }

  @Test func aStructWithNoFieldsHoldsNothing() {
    expands(
      """
      @Arbitrary
      package struct Empty {
        class var count: Int { 0 }
      }
      """,
      to: #"""
        package struct Empty {
          class var count: Int { 0 }
        }

        extension Empty: Proptastic.Arbitrary {
            package static func arbitrary(
              from source: Proptastic.Source, byType: Proptastic.ByType
            ) -> Self {
              byType.record(Self.self) {
                  Self()
              }
            }
        }
        """#)
  }

  @Test func anEnumIsOneOfItsCasesEachDrawnByType() {
    expands(expressionSource, to: expressionExpanded)
  }

  @Test func aTypeThatsArbitraryAlreadyGetsNoExtension() {
    expands(
      "@Arbitrary struct Line: Arbitrary {}", to: "struct Line: Arbitrary {}", conforming: false)
  }

  @Test func aTypeItCantDrawIsRefusedSayingWhy() {
    let generic =
      "@Arbitrary doesn't take a generic type yet: write `extension Pair: Arbitrary` by hand"
    expands("@Arbitrary\nstruct Pair<T> {}", to: "struct Pair<T> {}", refused: generic)
    expands("@Arbitrary\nenum Pair<T> {}", to: "enum Pair<T> {}", refused: generic)
    expands(
      "@Arbitrary\nclass Line {}", to: "class Line {}",
      refused: "@Arbitrary is for a struct or an enum")
    expands(
      "@Arbitrary\nenum Never {}", to: "enum Never {}",
      refused: "Never has no cases, so it has no values to draw")
  }

  @Test func thePluginProvidesTheMacro() {
    #expect(
      Plugin().providingMacros.map(String.init(describing:)) == [
        "ArbitraryMacro", "StepBuilderMacro", "HandleMacro",
      ])
  }
}
