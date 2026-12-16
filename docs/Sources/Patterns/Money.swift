// The code the pattern pages test, each with the bug its page's property finds.

// snippet: money
/// Amounts of money as people write them: 12.34 for 1234 cents.
public enum Money {
  /// `cents` as people write them.
  public static func format(_ cents: Int) -> String {
    "\(cents / 100).\(cents % 100)"
  }

  /// The cents `text` writes, or nil.
  public static func parse(_ text: String) -> Int? {
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 2, let whole = Int(parts[0]) else { return nil }
    let padded = parts[1].padding(toLength: 2, withPad: "0", startingAt: 0)
    guard let fraction = Int(padded) else { return nil }
    return whole * 100 + fraction
  }
}
// end snippet
