import Foundation
import Testing

/// What a failed expectation says, its values in their places.
///
/// Up to Swift 6.3 an issue's kind says them itself, `Expectation failed: (paid → 0) == 5`. From
/// 6.4 it says only the code, `paid == 5`, and Swift Testing prints the values on lines of their
/// own, which a report of proptastic's never has. They are still in the expression it evaluated,
/// which is `Codable`, so they're read from there and put back.
struct Valued: Decodable {
  /// The code, as it's written in the test.
  let code: String
  /// What it was, where it was worked out.
  let value: String?
  /// Its operands or arguments, in the order they're written.
  let parts: [Valued]

  init(code: String, value: String? = nil, parts: [Valued] = []) {
    (self.code, self.value, self.parts) = (code, value, parts)
  }

  /// The code with each part's value after it: an operand in parentheses, `(paid → 0) == 5`, and
  /// an argument as it stands, `free(basket → [])`. A part whose code is its value, a literal,
  /// has none, and neither has the whole, which failed.
  var said: String {
    var said = ""
    var rest = code[...]
    for part in parts {
      guard let place = rest.range(of: part.code) else { continue }
      said += rest[..<place.lowerBound]
      let before = said.last
      rest = rest[place.upperBound...]
      if !part.parts.isEmpty {
        said += part.said
      } else if let value = part.value, value != part.code, value != "()" {
        let opens = before == "(" || said.hasSuffix(", ") || said.hasSuffix(": ")
        let closes = rest.first == ")" || rest.first == ","
        said += opens && closes ? "\(part.code) → \(value)" : "(\(part.code) → \(value))"
      } else {
        said += part.code
      }
    }
    return said + rest
  }

  /// What `kind` says, with its expression's values, where it left them out and they can be read.
  static func said(by kind: Issue.Kind) -> String {
    let plain = String(describing: kind)
    #if compiler(>=6.4)
      guard case .expectationFailed(let expectation) = kind,
        let evaluated = evaluated(by: expectation)
      else { return plain }
      let bare = "Expectation failed: " + evaluated.code
      guard plain.hasPrefix(bare) else { return plain }
      return "Expectation failed: " + evaluated.said + plain.dropFirst(bare.count)
    #else
      return plain
    #endif
  }

  /// The expression `expectation` evaluated, where Swift Testing's form of it is the one known.
  static func evaluated(by expectation: Expectation) -> Valued? {
    let stored = Mirror(reflecting: expectation).children
    guard
      let expression = stored.first(where: { $0.label == "evaluatedExpression" })?.value
        as? any Encodable,
      let encoded = try? JSONEncoder().encode(expression)
    else { return nil }
    return try? JSONDecoder().decode(Valued.self, from: encoded)
  }

  private enum Expression: String, CodingKey {
    case kind, runtimeValue
    case subexpressions = "_subexpressions"
  }

  private struct Kind: Decodable {
    struct Generic: Decodable { let _0: String }
    let generic: Generic
  }

  private struct Value: Decodable { let description: String }

  init(from decoder: any Decoder) throws {
    let read = try decoder.container(keyedBy: Expression.self)
    code = try read.decode(Kind.self, forKey: .kind).generic._0
    value = try read.decodeIfPresent(Value.self, forKey: .runtimeValue)?.description
    parts = try read.decode([Valued].self, forKey: .subexpressions)
  }
}
