// "Follow a model": a trading desk whose decision is wrong at the edge, and the orders it decides.

// snippet: follows-order
/// An order of `quantity` at a desk holding `held`, with its `limit`.
public struct Order: Codable {
  /// What the desk holds already.
  public let held: Int
  /// What the order adds.
  public let quantity: Int
  /// The most the desk may hold.
  public let limit: Int

  /// An order of `quantity` beside `held`, within `limit`.
  public init(held: Int, quantity: Int, limit: Int) {
    (self.held, self.quantity, self.limit) = (held, quantity, limit)
  }
}
// end snippet

// snippet: follows-desk
/// A trading desk's decision: whether an order fits beside what's held,
/// within the limit.
public func canExecute(held: Int, quantity: Int, limit: Int) -> Bool {
  held + quantity < limit
}
// end snippet
