// "Follow a model": a counter that batches its increments, with a bug in the batching.

// snippet: following-batched-counter
/// Counts, adding increments to the total four at a time.
public struct BatchedCounter {
  private var total: UInt64 = 0
  private var pending: UInt64 = 0

  /// A counter at zero.
  public init() {}

  /// Adds one.
  public mutating func increment() {
    pending += 1
    if pending == 4 {
      pending = 0
      total += pending
    }
  }

  /// Back to zero.
  public mutating func reset() {
    total = 0
    pending = 0
  }

  /// The count.
  public func get() -> UInt64 {
    total + pending
  }
}
// end snippet
