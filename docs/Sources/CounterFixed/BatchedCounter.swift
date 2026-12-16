// "Follow a model": the counter with its two lines swapped, a module of its own, so the page
// shows it as the reader's `BatchedCounter.swift` has it.

// snippet: following-batched-counter-fixed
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
      total += pending
      pending = 0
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
