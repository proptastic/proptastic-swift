import SwiftSyntax

/// A struct's fields as `@Arbitrary` draws them: each stored property its memberwise initializer
/// takes, in the order declared, by its key path.
struct Fields {
  /// The fields' names, in the order declared.
  let names: [String]
  /// The struct's name, as a key path names it.
  let type: String

  /// The fields `members` declares, of the struct `type`.
  init(of members: MemberBlockSyntax, in type: String) {
    self.type = type
    names = members.members.flatMap { member in
      member.decl.as(VariableDeclSyntax.self).map(Self.drawn) ?? []
    }
  }

  /// The names of the stored properties `variable` declares that the memberwise initializer
  /// takes: not a static one, a lazy one, a computed one, or a `let` with a value of its own.
  static func drawn(_ variable: VariableDeclSyntax) -> [String] {
    let modifiers = Set(variable.modifiers.map(\.name.text))
    guard modifiers.isDisjoint(with: ["static", "class", "lazy"]) else { return [] }
    let constant = variable.bindingSpecifier.tokenKind == .keyword(.let)
    return variable.bindings.compactMap { binding in
      guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
        !(constant && binding.initializer != nil), stored(binding.accessorBlock)
      else { return nil }
      return name
    }
  }

  /// Whether a property with `accessors` is stored: it has none, or only observers.
  static func stored(_ accessors: AccessorBlockSyntax?) -> Bool {
    guard let accessors else { return true }
    guard case .accessors(let list) = accessors.accessors else { return false }
    return list.allSatisfy { accessor in
      [.keyword(.willSet), .keyword(.didSet)].contains(accessor.accessorSpecifier.tokenKind)
    }
  }

  /// The struct, made with its memberwise initializer, each field drawn by its key path.
  var draw: String {
    let arguments = names.map { name in
      "\(name): byType.field(\\\(type).\(name), from: source)"
    }
    return "byType.record(Self.self) { Self(\(arguments.joined(separator: ", "))) }"
  }

  /// Each field, by its key path.
  var holds: [String] {
    names.map { name in "parts.holds(\\\(type).\(name))" }
  }
}
