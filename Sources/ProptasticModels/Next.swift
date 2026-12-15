/// A spec's next-state relation, in the one shape proptastic can add a history variable to: actions
/// joined by `\/`, each perhaps under `\E`. Each action, written again, also records itself and its
/// arguments in `last`. A bulleted `\/` list is read by its column, as TLA+ reads it: a token that
/// starts a line at or left of the list's column ends the list's item.
indirect enum Next: Equatable {
  /// Any of several: `A \/ B`.
  case any([Next])
  /// `\E o \in Orders : body`: the binders as the spec wrote them, and the body.
  case exists(String, Next)
  /// `Reserve(o)`, or `Write`: an action, and its arguments as the spec wrote them.
  case action(String, String)

  /// Words that start an expression, never an action.
  static let keywords: Set = [
    "IF", "THEN", "ELSE", "LET", "IN", "CASE", "OTHER", "UNCHANGED", "TRUE", "FALSE", "ENABLED",
    "CHOOSE", "EXCEPT", "DOMAIN", "SUBSET", "UNION",
  ]

  /// The relation written again, each action recording itself in `last`.
  var followed: String {
    switch self {
    case .any(let choices): "(" + choices.map(\.followed).joined(separator: " \\/ ") + ")"
    case .exists(let binders, let body): "(\\E \(binders) : \(body.followed))"
    case .action(let name, let arguments) where arguments.isEmpty:
      "(\(name) /\\ last' = <<\"\(name)\">>)"
    case .action(let name, let arguments):
      "(\(name)(\(arguments)) /\\ last' = <<\"\(name)\", \(arguments)>>)"
    }
  }

  /// The actions it's made of, by name, in the order it has them.
  var actions: [String] {
    switch self {
    case .any(let choices): choices.flatMap(\.actions)
    case .exists(_, let body): body.actions
    case .action(let name, _): [name]
    }
  }
}

/// Reads a relation's tokens into a `Next`, or says where it isn't that shape.
final class NextParser {
  private let source: [Character]
  private let tokens: [Token]
  private var at = 0

  init(_ source: [Character], _ tokens: [Token]) {
    self.source = source
    self.tokens = tokens
  }

  /// The whole relation.
  func parse() throws(NotFollowable) -> Next {
    let next = try disjunction(within: nil)
    guard at == tokens.count else { throw unexpected() }
    return next
  }

  /// The token at `at`, none past the end.
  private var current: Token? { at < tokens.count ? tokens[at] : nil }

  /// `A \/ B`, or a bulleted list, its items ending at column `limit` when it's in one.
  private func disjunction(within limit: Int?) throws(NotFollowable) -> Next {
    if peek("\\/") { return try bullets(within: limit) }
    var choices = [try term(within: limit)]
    while peek("\\/"), !ends(limit) {
      at += 1
      choices.append(try term(within: limit))
    }
    return Self.oneOrAll(choices)
  }

  /// `\/ A \/ B`, a bullet each, at the first bullet's column.
  private func bullets(within limit: Int?) throws(NotFollowable) -> Next {
    let column = tokens[at].column
    var choices: [Next] = []
    repeat {
      at += 1
      choices.append(try disjunction(within: column))
    } while current.map { token in token.is("\\/") && token.first && token.column == column }
      ?? false
    guard ends(limit) else { throw unexpected() }
    return Self.oneOrAll(choices)
  }

  /// An action, a `\E` over a relation, or a relation in brackets.
  private func term(within limit: Int?) throws(NotFollowable) -> Next {
    guard !ends(limit), let token = current else {
      throw NotFollowable(reason: "Next ends where an action was expected")
    }
    if token.is("\\E") {
      at += 1
      let binders = try until(":")
      return .exists(binders, try disjunction(within: limit))
    }
    if token.is("(") {
      at += 1
      let inside = try disjunction(within: nil)
      try expect(")")
      return inside
    }
    guard token.identifier, !Next.keywords.contains(token.text) else { throw unexpected() }
    at += 1
    return .action(token.text, peek("(") ? try arguments() : "")
  }

  /// The source up to `end` at depth zero, which is read too.
  private func until(_ end: String) throws(NotFollowable) -> String {
    let from = at
    var depth = 0
    while let token = current, depth != 0 || !token.is(end) {
      if ["(", "[", "{", "<<"].contains(token.text) { depth += 1 }
      if [")", "]", "}", ">>"].contains(token.text) { depth -= 1 }
      at += 1
    }
    guard from != at, at != tokens.count else { throw unexpected() }
    let text = String(source[tokens[from].start..<tokens[at - 1].end])
    at += 1
    return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  /// `(o, p)`: what's inside the brackets.
  private func arguments() throws(NotFollowable) -> String {
    at += 1
    if peek(")") {
      at += 1
      return ""
    }
    return try until(")")
  }

  private func expect(_ text: String) throws(NotFollowable) {
    guard peek(text) else { throw unexpected() }
    at += 1
  }

  private func peek(_ text: String) -> Bool {
    current?.is(text) ?? false
  }

  /// Whether the next token ends an item of a list at column `limit`, or there's none.
  private func ends(_ limit: Int?) -> Bool {
    guard let token = current else { return true }
    return token.is(")") || limit.map { limit in token.first && token.column <= limit } ?? false
  }

  private func unexpected() -> NotFollowable {
    guard let token = current else { return NotFollowable(reason: "Next ends early") }
    return NotFollowable(
      reason: "Next has `\(token.text)` at line \(token.line), where it can have only actions "
        + "joined by \\/, each perhaps under \\E")
  }

  /// One choice as itself, several as any of them.
  private static func oneOrAll(_ choices: [Next]) -> Next {
    choices.count == 1 ? choices[0] : .any(choices)
  }
}

/// Why a spec can't be followed: what's wrong, and where.
package struct NotFollowable: Error, Equatable {
  package let reason: String
}
