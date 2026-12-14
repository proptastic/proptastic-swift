import SwiftSyntax

/// The words Swift keeps for itself where a function's name goes: a handles' reference,
/// `BankingStep.account(1)`, is a function, so none can name one.
let keywords: Set<String> = [
  "associatedtype", "borrowing", "class", "consuming", "deinit", "enum", "extension",
  "fileprivate", "func", "import", "init", "inout", "internal", "let", "nonisolated", "open",
  "operator", "private", "precedencegroup", "protocol", "public", "rethrows", "static", "struct",
  "subscript", "typealias", "var", "break", "case", "catch", "continue", "default", "defer", "do",
  "else", "fallthrough", "for", "guard", "if", "in", "repeat", "return", "throw", "switch",
  "where", "while", "Any", "as", "await", "false", "is", "nil", "self", "Self", "super", "throws",
  "true", "try",
]

/// Why `@StepBuilder` refuses something, at the syntax it's about.
struct Refusal: Error {
  let at: Syntax
  let why: StepRefused
}

/// One `@Handle` on a step's method (decision 105): the handles' name and where it's written, and
/// the parameters the step draws from them, each with where it's written; none for one that keeps
/// what the step returns.
struct HandleMark {
  let name: String
  let at: Syntax
  let drawn: [Listed]

  /// A string `@Handle` lists, and where.
  struct Listed {
    let text: String
    let at: Syntax
  }

  /// Each `@Handle` among `attributes`, in order; refused where one's arguments aren't string
  /// literals.
  static func marks(_ attributes: AttributeListSyntax) throws(Refusal) -> [HandleMark] {
    var marks: [HandleMark] = []
    for case .attribute(let attribute) in attributes
    where attribute.attributeName.trimmedDescription == "Handle" {
      marks.append(try HandleMark(attribute))
    }
    return marks
  }

  /// The mark `attribute` makes: `@Handle("account")` or `@Handle("account", on: "from")`.
  init(_ attribute: AttributeSyntax) throws(Refusal) {
    guard case .argumentList(let arguments)? = attribute.arguments, !arguments.isEmpty else {
      throw Refusal(at: Syntax(attribute), why: .handleNotLiteral)
    }
    let listed = try arguments.map { argument throws(Refusal) in
      let expression = argument.expression
      guard let text = expression.as(StringLiteralExprSyntax.self)?.representedLiteralValue else {
        throw Refusal(at: Syntax(expression), why: .handleNotLiteral)
      }
      return Listed(text: text, at: Syntax(expression))
    }
    (name, at) = (listed[0].text, listed[0].at)
    drawn = Array(listed.dropFirst())
  }
}

/// One place a protocol names handles: their name, the type of the values, and where.
struct NamedHandle {
  let name: String
  let type: String
  let at: Syntax
}

extension StepMethod {
  /// The step as `marks` mark it: keeping what it returns, or drawing the parameters listed from
  /// handles; refused at a mark that can't be.
  func marked(by marks: [HandleMark]) throws(Refusal) -> StepMethod {
    var step = self
    for mark in marks {
      if mark.drawn.isEmpty {
        guard let returned else { throw Refusal(at: mark.at, why: .keepsNothing(mark.name, name)) }
        guard step.keeps == nil else { throw Refusal(at: mark.at, why: .keepsTwice) }
        step.keeps = NamedHandle(name: mark.name, type: returned, at: mark.at)
      }
      for listed in mark.drawn {
        guard let place = step.arguments.firstIndex(where: { each in each.name == listed.text })
        else { throw Refusal(at: listed.at, why: .noParameter(listed.text, name)) }
        guard step.arguments[place].handle == nil else {
          throw Refusal(at: listed.at, why: .drawnTwice(listed.text))
        }
        step.arguments[place].handle = NamedHandle(
          name: mark.name, type: step.arguments[place].type, at: mark.at)
      }
    }
    return step
  }

  /// Each place the step names handles: what it keeps, and each argument it draws.
  var handles: [NamedHandle] {
    (keeps.map { kept in [kept] } ?? []) + arguments.compactMap(\.handle)
  }
}

/// Why the handles `named` can't be, each at its name: a name that isn't a word a number can
/// follow, a keyword, a step's own name, one of `steps`, or one with two types.
func handleRefusals(of named: [NamedHandle], steps: Set<String>) -> [Refusal] {
  var types: [String: String] = [:]
  var refusals: [Refusal] = []
  for handle in named {
    let name = handle.name
    let why: StepRefused
    if !isWord(name) {
      why = .notWord(name)
    } else if keywords.contains(name) {
      why = .keyword(name)
    } else if steps.contains(name) {
      why = .stepsName(name)
    } else if let other = types[name], other != handle.type {
      why = .twoTypes(name, other, handle.type)
    } else {
      types[name] = handle.type
      continue
    }
    refusals.append(Refusal(at: handle.at, why: why))
  }
  return refusals
}

/// Whether `name` reads as one word with a number after it: a letter, then letters, digits or
/// underscores, not ending in a digit.
func isWord(_ name: String) -> Bool {
  name.wholeMatch(of: /[A-Za-z](?:[A-Za-z0-9_]*[A-Za-z_])?/) != nil
}
