// "From code to design": the trading desk as the guide inherits it. An order is checked against
// the position and executed later, so other orders' steps can run between one order's check and
// its execution.

/// An order's state, as the spec spells it: `Status.approved.rawValue` is `"approved"`.
public enum Status: String {
  case new, approved, rejected, done
}

/// The inherited desk.
public struct TradingDesk {
  let quantity: Int
  let limit: Int
  /// The position.
  public private(set) var position: Int
  var statuses: [String: Status] = [:]
  /// The orders executed, in the order they were: the record reports read.
  public private(set) var fills: [String] = []

  /// A desk at `start`, ordering `quantity` at a time up to `limit`.
  public init(start: Int, quantity: Int, limit: Int) {
    (position, self.quantity, self.limit) = (start, quantity, limit)
  }

  // snippet: inherited-desk
  /// Approves a new order if it fits beside the position, else rejects it.
  public mutating func check(_ order: String) {
    guard status(order) == .new else { return }
    let fits = position + quantity <= limit
    statuses[order] = fits ? .approved : .rejected
  }

  /// Executes an approved order: the position takes its quantity.
  public mutating func execute(_ order: String) {
    guard status(order) == .approved else { return }
    position += quantity
    statuses[order] = .done
    fills.append(order)
  }
  // end snippet

  /// An order's status.
  public func status(_ order: String) -> Status {
    statuses[order] ?? .new
  }
}
