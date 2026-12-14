import SwiftCompilerPlugin
import SwiftSyntaxMacros

/// The macros `ProptasticMacros` declares, as the compiler finds them.
@main
struct Plugin: CompilerPlugin {
  /// Each macro's implementation.
  let providingMacros: [Macro.Type] = [
    ArbitraryMacro.self, StepBuilderMacro.self, HandleMacro.self,
  ]
}
