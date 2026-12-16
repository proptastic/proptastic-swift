// "Stateful testing": a bank that numbers its accounts as it opens them.

// snippet: stateful-numbered-bank
/// A bank whose accounts are opened as they're needed, each with a
/// number of its own: a transfer reads both balances before it writes
/// either, so a transfer to the same account pays it twice.
public struct NumberedBank {
  private var balances: [Int: Int] = [:]
  private var next = 0

  /// A bank with no accounts.
  public init() {}

  /// Opens an account at zero, and its number.
  public mutating func open() -> Int {
    next += 1
    balances[next] = 0
    return next
  }

  /// Adds `amount` cents to `account`.
  public mutating func deposit(_ account: Int, amount: Int) {
    balances[account, default: 0] += amount
  }

  /// Moves `amount` cents, if the payer has them.
  public mutating func transfer(from: Int, to: Int, amount: Int) {
    let fromBalance = balances[from, default: 0]
    let toBalance = balances[to, default: 0]
    if fromBalance >= amount {
      balances[from] = fromBalance - amount
      balances[to] = toBalance + amount
    }
  }

  /// Closes the account, paying out what's in it.
  public mutating func close(_ account: Int) -> Int {
    balances.removeValue(forKey: account) ?? 0
  }
  // end snippet

  /// The cents in every account.
  public var total: Int { balances.values.reduce(0, +) }
}
