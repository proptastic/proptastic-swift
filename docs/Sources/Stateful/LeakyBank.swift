// "Stateful testing": a bank with a bug three steps deep.

// snippet: stateful-leaky-bank
/// A bank whose withdrawal checks what was ever paid in, not what's
/// there: after a transfer out, a withdrawal can pay out money the
/// account no longer has.
public struct LeakyBank {
  /// Each account's cents, by name.
  public private(set) var balances: [String: Int] = [:]
  private var paidIn: [String: Int] = [:]

  /// A bank with no accounts.
  public init() {}

  /// Adds `amount` cents to the account `to`.
  public mutating func deposit(to: String, amount: Int) {
    balances[to, default: 0] += amount
    paidIn[to, default: 0] += amount
  }

  /// Takes `amount` cents from the account, if it was paid in.
  public mutating func withdraw(from: String, amount: Int) {
    if paidIn[from, default: 0] >= amount {
      balances[from, default: 0] -= amount
      paidIn[from, default: 0] -= amount
    }
  }

  /// Moves `amount` cents, if the payer has them.
  public mutating func transfer(from: String, to: String, amount: Int) {
    if balances[from, default: 0] >= amount {
      balances[from, default: 0] -= amount
      balances[to, default: 0] += amount
    }
  }
  // end snippet

  /// The cents in every account.
  public var total: Int { balances.values.reduce(0, +) }
}
