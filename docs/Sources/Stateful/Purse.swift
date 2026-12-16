// "Stateful testing": a purse whose withdrawal is off by one.

// snippet: stateful-purse
/// A purse that refuses a withdrawal of everything in it: it checks
/// `amount >= balance` where it means `amount > balance`.
public struct Purse {
  /// The cents in it.
  public private(set) var balance = 0

  /// An empty purse.
  public init() {}

  /// Puts `amount` cents in.
  public mutating func deposit(_ amount: Int) {
    balance += amount
  }

  /// Takes `amount` cents out, and whether it did.
  public mutating func withdraw(_ amount: Int) -> Bool {
    if amount >= balance {
      return false
    }
    balance -= amount
    return true
  }
}
// end snippet
