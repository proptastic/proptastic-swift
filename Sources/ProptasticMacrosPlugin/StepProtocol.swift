import SwiftSyntax

/// The most arguments a step takes, as `.step` does.
let mostArguments = 6

/// The names the steps type has methods of already, or that `.step` has: a step can't take one.
let takenNames: Set<String> = ["steps", "step", "when", "invariant"]

/// A protocol of steps as `@StepBuilder` reads it: its name, the access its types need, and its
/// steps, each requirement that's an instance method, in the order declared.
struct StepProtocol {
  /// The protocol's name.
  let name: String
  /// `public `, `package ` or nothing: the access the types beside it need.
  let access: String
  /// The steps that can be steps, in the order declared.
  let steps: [StepMethod]
  /// Each method that can't be a step, and why.
  let refusals: [(at: TokenSyntax, why: StepRefused)]

  /// The protocol `declaration` declares; refused when it isn't one, it's generic, or it has no
  /// step to take.
  init(_ declaration: some DeclSyntaxProtocol) throws {
    guard let declared = declaration.as(ProtocolDeclSyntax.self) else {
      throw StepRefused.notProtocol
    }
    name = declared.name.text
    access = Drawn.access(of: declared.modifiers)
    guard declared.primaryAssociatedTypeClause == nil else { throw StepRefused.generic(name) }
    let methods = declared.memberBlock.members.compactMap { member in
      member.decl.as(FunctionDeclSyntax.self)
    }
    var seen: Set<String> = []
    var steps: [StepMethod] = []
    var refusals: [(at: TokenSyntax, why: StepRefused)] = []
    for method in methods where !Self.isStatic(method) {
      do {
        steps.append(
          try StepMethod(method, of: name, taken: !seen.insert(method.name.text).inserted))
      } catch {
        refusals.append((method.name, error))
      }
    }
    guard !(steps.isEmpty && refusals.isEmpty) else { throw StepRefused.noSteps(name) }
    (self.steps, self.refusals) = (steps, refusals)
  }

  /// Whether `method` is the type's, not the state's: `static` or `class`.
  static func isStatic(_ method: FunctionDeclSyntax) -> Bool {
    method.modifiers.contains { modifier in
      [.keyword(.static), .keyword(.class)].contains(modifier.name.tokenKind)
    }
  }
}

/// A step: the method's name, its arguments, and whether it throws and returns something, which
/// the step throws and drops.
struct StepMethod {
  let name: String
  let arguments: [StepArgument]
  let throwing: Bool
  let returning: Bool

  /// The step `method` declares, of the protocol `protocolName`, or why it can't be one; `taken`
  /// when a step before it has its name.
  init(_ method: FunctionDeclSyntax, of protocolName: String, taken: Bool) throws(StepRefused) {
    name = method.name.text
    let signature = method.signature
    if taken { throw .overloaded(name) }
    if takenNames.contains(name) { throw .takenName(name, protocolName) }
    if signature.effectSpecifiers?.asyncSpecifier != nil { throw .async }
    if method.genericParameterClause != nil { throw .genericStep }
    let parameters = Array(signature.parameterClause.parameters)
    if parameters.count > mostArguments { throw .tooMany }
    arguments = try parameters.enumerated().map { place, parameter throws(StepRefused) in
      try StepArgument(parameter, at: place, of: protocolName)
    }
    throwing = signature.effectSpecifiers?.throwsClause != nil
    returning = signature.returnClause != nil
  }
}

/// One argument of a step: its label, nil for none; its name inside the method, or `argument2` by
/// its place where it has none; and its type as written.
struct StepArgument {
  let label: String?
  let name: String
  let type: String

  /// The argument `parameter`, at `place`, of a step of the protocol `protocolName`; refused
  /// when it can't be drawn.
  init(_ parameter: FunctionParameterSyntax, at place: Int, of protocolName: String)
    throws(StepRefused)
  {
    if parameter.ellipsis != nil { throw .variadic }
    let type = parameter.type
    if let attributed = type.as(AttributedTypeSyntax.self), !attributed.specifiers.isEmpty {
      throw .specified(attributed.specifiers.trimmedDescription)
    }
    if type.tokens(viewMode: .sourceAccurate).contains(where: { token in token.text == "Self" }) {
      throw .namesSelf(protocolName)
    }
    let first = parameter.firstName.text
    label = first == "_" ? nil : first
    let inner = parameter.secondName?.text ?? first
    name = inner == "_" ? "argument\(place + 1)" : inner
    self.type = type.trimmedDescription
  }
}
