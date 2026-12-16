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
  /// Each method, or handle, that can't be, and why.
  let refusals: [Refusal]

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
    var refusals: [Refusal] = []
    for method in methods where !Self.isStatic(method) {
      do {
        steps.append(
          try Self.step(method, of: name, taken: !seen.insert(method.name.text).inserted))
      } catch {
        refusals.append(error)
      }
    }
    guard !(steps.isEmpty && refusals.isEmpty) else { throw StepRefused.noSteps(name) }
    self.steps = steps
    self.refusals = refusals + handleRefusals(of: steps.flatMap(\.handles), steps: seen)
  }

  /// The step `method` declares, its handles marked; refused at its name, or at a mark.
  static func step(_ method: FunctionDeclSyntax, of protocolName: String, taken: Bool)
    throws(Refusal) -> StepMethod
  {
    let marks = try HandleMark.marks(method.attributes)
    let step: StepMethod
    do {
      step = try StepMethod(method, of: protocolName, taken: taken)
    } catch {
      throw Refusal(at: Syntax(method.name), why: error)
    }
    return try step.marked(by: marks)
  }

  /// Whether `method` is the type's, not the state's: `static` or `class`.
  static func isStatic(_ method: FunctionDeclSyntax) -> Bool {
    method.modifiers.contains { modifier in
      [.keyword(.static), .keyword(.class)].contains(modifier.name.tokenKind)
    }
  }
}

/// A step: the method's name, its arguments, whether it awaits and whether it throws, and what it
/// returns, which the step drops, or keeps as handles.
struct StepMethod {
  let name: String
  var arguments: [StepArgument]
  /// Whether the method is `async`, so its step awaits it.
  let awaiting: Bool
  let throwing: Bool
  /// The type it returns, as written; nil when it returns nothing.
  let returned: String?
  /// The handles it keeps what it returns as, when `@Handle("account")` marks it.
  var keeps: NamedHandle?

  /// The step `method` declares, of the protocol `protocolName`, or why it can't be one; `taken`
  /// when a step before it has its name.
  init(_ method: FunctionDeclSyntax, of protocolName: String, taken: Bool) throws(StepRefused) {
    name = method.name.text
    let signature = method.signature
    if taken { throw .overloaded(name) }
    if takenNames.contains(name) { throw .takenName(name, protocolName) }
    if method.genericParameterClause != nil { throw .genericStep }
    let parameters = Array(signature.parameterClause.parameters)
    if parameters.count > mostArguments { throw .tooMany }
    arguments = try parameters.enumerated().map { place, parameter throws(StepRefused) in
      try StepArgument(parameter, at: place, of: protocolName)
    }
    awaiting = signature.effectSpecifiers?.asyncSpecifier != nil
    throwing = signature.effectSpecifiers?.throwsClause != nil
    returned = signature.returnClause?.type.trimmedDescription
  }
}

/// One argument of a step: its label, nil for none; its name inside the method, or `argument2` by
/// its place where it has none; and its type as written.
struct StepArgument {
  let label: String?
  let name: String
  let type: String
  /// The handles it's drawn from, when `@Handle(…, on:)` lists it; nil for one drawn from a
  /// domain.
  var handle: NamedHandle?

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
