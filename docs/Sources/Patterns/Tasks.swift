import Foundation

// snippet: by-priority
/// Lower priorities first: the difference says which is smaller.
public struct ByPriority: SortComparator {
  /// Lower first, or higher first.
  public var order = SortOrder.forward

  /// Lower priorities first.
  public init() {}

  /// Whether `one` sorts before `other`.
  public func compare(_ one: Int32, _ other: Int32) -> ComparisonResult {
    let difference = one &- other
    if difference < 0 { return .orderedAscending }
    return difference > 0 ? .orderedDescending : .orderedSame
  }
}
// end snippet

// snippet: identifier
/// An identifier of ASCII letters, digits, `_` and `-`, the same whatever
/// its letters' case.
public struct Identifier: Hashable {
  /// The identifier as written.
  public let text: String

  /// The identifier `text`.
  public init(_ text: String) { self.text = text }

  /// Whether two identifiers are the same, whatever their case.
  public static func == (one: Identifier, other: Identifier) -> Bool {
    one.text.lowercased() == other.text.lowercased()
  }

  /// Hashes the identifier.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(text)
  }
}
// end snippet
