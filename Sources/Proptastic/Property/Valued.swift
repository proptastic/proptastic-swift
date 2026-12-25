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

  /// The code with each part's value after it, as Swift 6.3 words it: an operand in parentheses,
  /// `(paid → 0) == 5`; an argument and a property as they stand, `free(basket → [])` and
  /// `(fee → 0.00).isZero → true`; and what `!` negates whole, `!(free(basket → []) → true)`. A
  /// part whose code is its value, a literal, has none, and neither has the whole, which failed.
  var said: String {
    var said = ""
    var rest = Substring(code)
    for part in parts {
      guard let place = rest.range(of: part.code) else { continue }
      said += rest[..<place.lowerBound]
      rest = rest[place.upperBound...]
      if let valued = part.valued {
        let opens = said.last == "(" || said.hasSuffix(", ") || said.hasSuffix(": ")
        let argument = opens && (rest.first == ")" || rest.first == ",")
        said += argument || said.last == "." ? valued : "(\(valued))"
      } else {
        said += part.said
      }
    }
    return said + rest
  }

  /// The code, its own parts' values in it, and what it was; nil where that says no more.
  private var valued: String? {
    guard let value, value != code, value != "()" else { return nil }
    return "\(said) → \(value)"
  }

  /// What `kind` says, with its expression's values, where it left them out and they can be read.
  static func said(by kind: Issue.Kind) -> String {
    let plain = String(describing: kind)
    #if compiler(>=6.4)
      if case .expectationFailed(let expectation) = kind {
        return said(plain, of: expectation)
      }
    #endif
    return plain
  }

  /// `plain`, what a failed `expectation` says, with the values of the code it leads with; as it
  /// is where Swift Testing's form of the expression isn't the one known.
  static func said(_ plain: String, of expectation: Any) -> String {
    let stored = Mirror(reflecting: expectation).children
    guard
      let expression = stored.first(where: { $0.label == "evaluatedExpression" })?.value
        as? any Encodable,
      let encoded = try? JSONEncoder().encode(expression),
      let evaluated = try? JSONDecoder().decode(Valued.self, from: encoded)
    else { return plain }
    let bare = "Expectation failed: " + evaluated.code
    guard plain.hasPrefix(bare) else { return plain }
    return "Expectation failed: " + evaluated.said + plain.dropFirst(bare.count)
  }

  private enum Expression: String, CodingKey {
    case kind, runtimeValue
    case subexpressions = "_subexpressions"
  }

  private struct Value: Decodable { let description: String }

  init(from decoder: any Decoder) throws {
    let read = try decoder.container(keyedBy: Expression.self)
    code = try read.decode([String: [String: String]].self, forKey: .kind)["generic"]?["_0"] ?? ""
    value = try read.decodeIfPresent(Value.self, forKey: .runtimeValue)?.description
    parts = try read.decode([Valued].self, forKey: .subexpressions)
  }
}
