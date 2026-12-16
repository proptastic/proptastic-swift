// "Stateful testing": the steps a bank takes, the bank under test beside its model, and a branch
// that numbers its accounts.
import Bank
import Proptastic
import ProptasticMacros
import Stateful

// snippet: stateful-banking
/// The steps a bank takes: each method is one, named as it is.
@StepBuilder
protocol Banking {
  mutating func deposit(to: String, amount: Int)
  mutating func withdraw(from: String, amount: Int)
  mutating func transfer(from: String, to: String, amount: Int)
}
// end snippet

// snippet: stateful-accounts
/// The bank under test, and what each balance should be.
struct Accounts: Banking, CustomStringConvertible {
  var bank = LeakyBank()
  var model = Bank()

  mutating func deposit(to: String, amount: Int) {
    bank.deposit(to: to, amount: amount)
    model.deposit(to: to, amount: amount)
  }

  mutating func withdraw(from: String, amount: Int) {
    bank.withdraw(from: from, amount: amount)
    model.withdraw(from: from, amount: amount)
  }

  mutating func transfer(from: String, to: String, amount: Int) {
    bank.transfer(from: from, to: to, amount: amount)
    model.transfer(from: from, to: to, amount: amount)
  }

  /// Whether the bank holds as much money as the model says.
  var moneyIsConserved: Bool { bank.total == model.total }

  /// Whether every balance in the bank is zero or more.
  var noneBelowZero: Bool {
    bank.balances.values.allSatisfy { cents in cents >= 0 }
  }

  /// The bank's balances, `alice = -1, bob = 1`: what a failure shows
  /// after its last step.
  var description: String {
    bank.balances.sorted { one, other in one.key < other.key }
      .map { name, cents in "\(name) = \(cents)" }
      .joined(separator: ", ")
  }
}
// end snippet

// snippet: stateful-operation
/// One thing a customer asks the bank to do, done on the bank and its
/// model alike.
enum Operation {
  case deposit(to: String, amount: Int)
  case withdrawal(from: String, amount: Int)
  case transfer(from: String, to: String, amount: Int)

  func apply(to accounts: inout Accounts) {
    switch self {
    case .deposit(let to, let amount):
      accounts.deposit(to: to, amount: amount)
    case .withdrawal(let from, let amount):
      accounts.withdraw(from: from, amount: amount)
    case .transfer(let from, let to, let amount):
      accounts.transfer(from: from, to: to, amount: amount)
    }
  }
}
// end snippet

// snippet: stateful-branching
/// A branch's steps: open keeps an account, the others draw one.
@StepBuilder
protocol Branching {
  @Handle("account")
  mutating func open() -> Int
  @Handle("account", on: "account")
  mutating func deposit(_ account: Int, amount: Int)
  @Handle("account", on: "from", "to")  // perhaps the same account
  mutating func transfer(from: Int, to: Int, amount: Int)
}
// end snippet

// snippet: stateful-branch
/// The bank under test, and what it should hold: paid in, less paid out.
struct Branch: Branching, CustomStringConvertible {
  var bank = NumberedBank()
  var held = 0

  mutating func open() -> Int {
    bank.open()
  }

  mutating func deposit(_ account: Int, amount: Int) {
    bank.deposit(account, amount: amount)
    held += amount
  }

  mutating func transfer(from: Int, to: Int, amount: Int) {
    bank.transfer(from: from, to: to, amount: amount)
  }

  mutating func close(_ account: Int) {
    held -= bank.close(account)
  }

  var moneyIsConserved: Bool { bank.total == held }

  var description: String { "holds \(bank.total), should hold \(held)" }
}
// end snippet

/// Who a step pays or pays from.
func people() -> some Domain<String> {
  elements("alice", "bob")
}

/// How many cents a step moves.
func amounts() -> some Domain<Int> {
  integers().atLeast(1).atMost(100)
}
