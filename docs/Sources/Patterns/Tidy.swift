import Foundation

// snippet: tidy
/// The name without spaces at either end, and one space between words.
public func tidy(_ name: String) -> String {
  name.trimmingCharacters(in: .whitespaces)
    .replacingOccurrences(of: "  ", with: " ")
}
// end snippet
