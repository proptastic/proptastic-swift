import SwiftSyntax
import SwiftSyntaxMacros

/// `@Handle`: a mark `@StepBuilder` reads on a method of its protocol, so it writes nothing of its
/// own; anywhere else it's refused, as nothing would read it.
public struct HandleMacro: PeerMacro {
  /// Nothing; refused on what isn't a method of a `@StepBuilder` protocol.
  public static func expansion(
    of node: AttributeSyntax,
    providingPeersOf declaration: some DeclSyntaxProtocol,
    in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] {
    let protocolDeclared = context.lexicalContext.first?.as(ProtocolDeclSyntax.self)
    let built = protocolDeclared?.attributes.contains { element in
      element.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "StepBuilder"
    }
    guard declaration.is(FunctionDeclSyntax.self), built == true else {
      throw StepRefused.handleOutside
    }
    return []
  }
}
