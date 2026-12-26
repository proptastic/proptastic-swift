import SwiftSyntax

/// An enum's cases as `@Arbitrary` draws them: one of them, in the order declared, each as likely,
/// its associated values drawn by type.
struct Cases {
  /// A case: its name, and its associated values.
  struct Case {
    let name: String
    let values: [Value]
  }

  /// An associated value: its label, if it has one, and its type.
  struct Value {
    let label: String?
    let type: String
  }

  /// The cases, in the order declared.
  let cases: [Case]

  /// The cases `members` declares, of the enum `type`; refused where there are none.
  init(of members: MemberBlockSyntax, in type: String) throws {
    cases = members.members.flatMap { member in
      member.decl.as(EnumCaseDeclSyntax.self)?.elements.map(Self.read) ?? []
    }
    guard !cases.isEmpty else { throw Refused.noCases(type) }
  }

  /// The case `element` declares.
  static func read(_ element: EnumCaseElementSyntax) -> Case {
    let parameters = element.parameterClause.map { clause in Array(clause.parameters) } ?? []
    let values = parameters.map { parameter in
      let label = parameter.firstName.map(\.text).flatMap { name in name == "_" ? nil : name }
      return Value(label: label, type: parameter.type.trimmedDescription)
    }
    return Case(name: element.name.text, values: values)
  }

  /// One of the cases, as `oneOf` picks.
  var draw: String {
    let each = cases.map { drawn in "  \(Self.variant(drawn)),\n" }.joined()
    return "byType.oneOf(Self.self, from: source, [\n\(each)])"
  }

  /// How many cases there are, then each type a case holds, once.
  var holds: [String] {
    var seen: Set<String> = []
    return ["parts.cases(\(cases.count))"]
      + cases.flatMap(\.values).map(\.type).filter { type in seen.insert(type).inserted }
      .map { type in "parts.holds(\(type).self)" }
  }

  /// The case as `oneOf` takes it: the types it holds, and how it's drawn.
  static func variant(_ drawn: Case) -> String {
    guard !drawn.values.isEmpty else {
      return "Proptastic.Variant(holds: { _ in }, draw: { _, _ in .\(drawn.name) })"
    }
    let holds = drawn.values.map { value in "parts.holds(\(value.type).self)" }
    let values = drawn.values.map { value in
      (value.label.map { label in "\(label): " } ?? "")
        + "byType.draw(\(value.type).self, from: source)"
    }
    return "Proptastic.Variant(holds: { parts in \(holds.joined(separator: "\n")) }, "
      + "draw: { source, byType in .\(drawn.name)(\(values.joined(separator: ", "))) })"
  }
}
