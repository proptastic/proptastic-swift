import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// `@StepBuilder`: beside a protocol of steps, `BankingSteps`, a typed method per step taking a
/// domain per argument, and `BankingStep`, a function per step that pins it (decision 38).
public struct StepBuilderMacro: PeerMacro {
  /// `BankingSteps` and `BankingStep`; refused, saying why, on what isn't a protocol of steps, and
  /// at each method that can't be a step.
  public static func expansion(
    of node: AttributeSyntax,
    providingPeersOf declaration: some DeclSyntaxProtocol,
    in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] {
    let steps = try StepProtocol(declaration)
    for refusal in steps.refusals {
      context.diagnose(Diagnostic(node: refusal.at, message: refusal.why))
    }
    guard steps.refusals.isEmpty else { return [] }
    let sources = StepSources(steps)
    let stepsType = try StructDeclSyntax("\(raw: sources.stepsHead)") {
      for member in sources.stepsMembers {
        DeclSyntax("\(raw: member)")
      }
    }
    let pinsType = try EnumDeclSyntax("\(raw: sources.pinsHead)") {
      for member in sources.pinsMembers {
        DeclSyntax("\(raw: member)")
      }
    }
    return [DeclSyntax(stepsType), DeclSyntax(pinsType)]
  }
}

/// Why `@StepBuilder` can't make steps of a protocol, or of one of its methods.
enum StepRefused: Error, CustomStringConvertible, DiagnosticMessage {
  case notProtocol
  case generic(String)
  case noSteps(String)
  case overloaded(String)
  case takenName(String, String)
  case async
  case genericStep
  case tooMany
  case variadic
  case specified(String)
  case namesSelf(String)
  case handleNotLiteral
  case keepsNothing(String, String)
  case keepsTwice
  case noParameter(String, String)
  case drawnTwice(String)
  case notWord(String)
  case keyword(String)
  case stepsName(String)
  case twoTypes(String, String, String)
  case handleOutside

  var description: String {
    switch self {
    case .notProtocol: "@StepBuilder goes on a protocol: its methods are the steps"
    case .generic(let name):
      "@StepBuilder's protocol can't be generic: \(name)'s steps' arguments are typed"
    case .noSteps(let name): "\(name) has no method that isn't static, so no step to take"
    case .overloaded(let name): "two steps called \(name): a pin names a step by its name"
    case .takenName(let name, let protocolName):
      "a step can't be called \(name): \(protocolName)Steps has a method of that name already"
    case .async: "a step can't be async: proptastic takes each step as it's drawn, without waiting"
    case .genericStep: "a step can't be generic: each argument is drawn from a typed domain"
    case .tooMany: "a step takes at most \(mostArguments) arguments, as .step(…) does"
    case .variadic: "a step's argument can't be variadic: write it as an array, which is drawn"
    case .specified(let specifier):
      "a step's argument can't be \(specifier): each is drawn, and given as a value"
    case .namesSelf(let name):
      "a step's argument can't name Self: the steps are for any state that conforms to \(name)"
    default: handleDescription
    }
  }

  /// What a refusal of a `@Handle` says.
  private var handleDescription: String {
    switch self {
    case .handleNotLiteral:
      "@Handle takes the handles' name, and the parameters drawn from them, as string literals: "
        + "@Handle(\"account\", on: \"from\")"
    case .keepsNothing(let name, let step):
      "@Handle(\"\(name)\") keeps what a step returns, and \(step) returns nothing"
    case .keepsTwice: "a step keeps what it returns as one handles: mark it with one @Handle(\"…\")"
    case .noParameter(let parameter, let step):
      "\(step) has no parameter called \(parameter): on: lists the parameters drawn from handles"
    case .drawnTwice(let parameter): "\(parameter) is drawn from handles twice: list it once"
    case .notWord(let name):
      "handles are named as a word a number can follow, such as \"account\": \"\(name)\""
    case .keyword(let name):
      "handles can't be called \(name): their reference, \(name)(1), is a function"
    case .stepsName(let name):
      "a step is called \(name) too: the handles' reference, \(name)(1), takes the step's name"
    case .twoTypes(let name, let one, let other):
      "the handles \"\(name)\" hold \(one) and \(other): give each name one type"
    default: "@Handle marks a method of a @StepBuilder protocol"
    }
  }

  var message: String { description }

  var diagnosticID: MessageID { MessageID(domain: "Proptastic", id: "StepBuilder") }

  var severity: DiagnosticSeverity { .error }
}
