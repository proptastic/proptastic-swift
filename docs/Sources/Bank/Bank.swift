// The banks the docs' pages test: accounts by name, in cents, and what a customer asks of one.
import Foundation

/// The bank: a transfer moves money only when the payer has it.
public struct Bank: Equatable {
  var balances: [String: Int] = [:]

  /// A bank with no accounts.
  public init() {}

  /// Opens the account `name` with `balance` cents.
  public mutating func open(_ name: String, _ balance: Int) {
    balances[name] = balance
  }

  /// The account's balance in cents, 0 for an account it doesn't have.
  public func balance(_ name: String) -> Int {
    balances[name, default: 0]
  }

  // snippet: transfer
  /// Moves `amount` cents from one account to another, if the payer has them.
  public mutating func transfer(from: String, to: String, amount: Int) {
    if balance(from) >= amount {
      balances[from, default: 0] -= amount
      balances[to, default: 0] += amount
    }
  }
  // end snippet

  /// Adds `amount` cents to the account `to`.
  public mutating func deposit(to: String, amount: Int) {
    balances[to, default: 0] += amount
  }

  /// Takes `amount` cents from the account, if it has them.
  public mutating func withdraw(from: String, amount: Int) {
    if balance(from) >= amount {
      balances[from, default: 0] -= amount
    }
  }

  /// The cents in every account.
  public var total: Int { balances.values.reduce(0, +) }
}

// snippet: transfer-record
/// A transfer between two accounts, as a value.
public struct Transfer {
  /// The account it pays from.
  public let from: String
  /// The account it pays to.
  public let to: String
  /// The cents it moves.
  public let amount: Int

  /// A transfer of `amount` cents from one account to another.
  public init(from: String, to: String, amount: Int) {
    (self.from, self.to, self.amount) = (from, to, amount)
  }

  /// Makes this transfer at `bank`.
  public func apply(to bank: inout Bank) {
    bank.transfer(from: from, to: to, amount: amount)
  }
}
// end snippet

// snippet: operation
/// One thing a customer asks the bank to do.
public enum Request {
  case deposit(to: String, amount: Int)
  case withdrawal(from: String, amount: Int)
  case transfer(Transfer)

  /// Does what was asked at `bank`.
  public func apply(to bank: inout Bank) {
    switch self {
    case .deposit(let to, let amount): bank.deposit(to: to, amount: amount)
    case .withdrawal(let from, let amount):
      bank.withdraw(from: from, amount: amount)
    case .transfer(let transfer): transfer.apply(to: &bank)
    }
  }
}
// end snippet

/// The bank, keeping one percent of each transfer in an account of its own. Its bug: it charges
/// the fee rounded down and keeps it rounded to the nearest cent.
public struct BankWithAFee: Equatable {
  var balances: [String: Int] = [:]

  /// A bank with no accounts.
  public init() {}

  /// Opens the account `name` with `balance` cents.
  public mutating func open(_ name: String, _ balance: Int) {
    balances[name] = balance
  }

  /// The account's balance in cents, 0 for an account it doesn't have.
  public func balance(_ name: String) -> Int {
    balances[name, default: 0]
  }

  // snippet: transfer-with-a-fee
  /// Moves `amount` cents, charging the payer a fee of one percent.
  public mutating func transfer(from: String, to: String, amount: Int) {
    let charged = amount + amount / 100
    if balance(from) >= charged {
      balances[from, default: 0] -= charged
      balances[to, default: 0] += amount
      let fee = Int((Double(amount) / 100).rounded())
      balances["fees", default: 0] += fee
    }
  }
  // end snippet

  /// The cents in every account, the fees among them.
  public var total: Int { balances.values.reduce(0, +) }
}
