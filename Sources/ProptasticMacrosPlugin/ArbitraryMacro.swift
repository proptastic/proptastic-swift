import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// `@Arbitrary`: an extension making a struct or an enum `Arbitrary`, a struct drawn field by
/// field and an enum as a `oneOf` of its cases in the order declared.
public struct ArbitraryMacro: ExtensionMacro {
  // The five parameters are `ExtensionMacro`'s requirement, which swift-syntax sets, not a type
  // waiting to be named here.
  /// The extension, or none where the type is `Arbitrary` already; refused, saying why, on a type
  /// that isn't a struct or an enum, or is generic.
  public static func expansion(  // swiftlint:disable:this function_parameter_count
    of node: AttributeSyntax,
    attachedTo declaration: some DeclGroupSyntax,
    providingExtensionsOf type: some TypeSyntaxProtocol,
    conformingTo protocols: [TypeSyntax],
    in context: some MacroExpansionContext
  ) throws -> [ExtensionDeclSyntax] {
    guard !protocols.isEmpty else { return [] }
    let drawn = try Drawn(declaration, type: type.trimmedDescription)
    let conformance = try ExtensionDeclSyntax("extension \(raw: drawn.type): Proptastic.Arbitrary")
    {
      for member in drawn.members {
        DeclSyntax("\(raw: member)")
      }
    }
    return [conformance]
  }
}

/// A struct or an enum as `@Arbitrary` draws it: how a value is drawn, and what it holds.
struct Drawn {
  /// The type's name, as the extension names it.
  let type: String
  /// `public `, `package ` or nothing: the access the type's members need.
  let access: String
  /// The body of `arbitrary(from:byType:)`.
  let draw: String
  /// The body of `holds(_:)`, a line for each part; empty where it holds none.
  let holds: [String]

  /// `declaration` drawn, named `type`; refused where it can't be.
  init(_ declaration: some DeclGroupSyntax, type: String) throws {
    self.type = type
    access = Self.access(of: declaration.modifiers)
    if let structure = declaration.as(StructDeclSyntax.self) {
      try Self.notGeneric(structure.genericParameterClause, type)
      let fields = Fields(of: structure.memberBlock, in: type)
      (draw, holds) = (fields.draw, fields.holds)
    } else if let enumeration = declaration.as(EnumDeclSyntax.self) {
      try Self.notGeneric(enumeration.genericParameterClause, type)
      let cases = try Cases(of: enumeration.memberBlock, in: type)
      (draw, holds) = (cases.draw, cases.holds)
    } else {
      throw Refused.notStructOrEnum
    }
  }

  /// Refuses a type with `generics`.
  static func notGeneric(_ generics: GenericParameterClauseSyntax?, _ type: String) throws {
    if generics != nil {
      throw Refused.generic(type)
    }
  }

  /// The access a conformance's members need for a type with `modifiers`.
  static func access(of modifiers: DeclModifierListSyntax) -> String {
    let said = modifiers.map(\.name.text)
    return said.contains("public") ? "public " : said.contains("package") ? "package " : ""
  }

  /// The extension's members, as source: `arbitrary(from:byType:)`, and `holds(_:)` where it
  /// holds a part.
  var members: [String] {
    let arbitrary = """
      \(access)static func arbitrary(
        from source: Proptastic.Source, byType: Proptastic.ByType
      ) -> Self {
        \(draw)
      }
      """
    let holding = """
      \(access)static func holds(_ parts: inout Proptastic.Parts) {
        \(holds.joined(separator: "\n"))
      }
      """
    return holds.isEmpty ? [arbitrary] : [arbitrary, holding]
  }
}

/// Why `@Arbitrary` can't make a type `Arbitrary`.
enum Refused: Error, CustomStringConvertible {
  case generic(String)
  case notStructOrEnum
  case noCases(String)

  var description: String {
    switch self {
    case .generic(let type):
      return "@Arbitrary doesn't take a generic type yet: write `extension \(type): Arbitrary` "
        + "by hand"
    case .notStructOrEnum:
      return "@Arbitrary is for a struct or an enum"
    case .noCases(let type):
      return "\(type) has no cases, so it has no values to draw"
    }
  }
}
