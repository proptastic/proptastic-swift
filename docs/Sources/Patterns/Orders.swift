import Synchronization

/// Orders priced with a discount the first time: the health checks page's nondeterministic check.
public enum Orders {
  /// The orders discounted so far, kept past each call.
  private static let discounted = Mutex<Set<String>>([])

  // snippet: discounted
  /// An order's total, a tenth off the first time it's priced: the
  /// orders discounted kept in a cache that outlives each call.
  public static func priced(_ order: String, _ total: Int) -> Int {
    let first = discounted.withLock { seen in seen.insert(order).inserted }
    return first ? total - total / 10 : total
  }
  // end snippet
}
