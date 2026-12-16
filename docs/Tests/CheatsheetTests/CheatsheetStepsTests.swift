// The cheatsheet's steps: a protocol of steps, one that opens accounts the others draw.
import Proptastic
import ProptasticMacros
import Testing

// snippet: cheatsheet-step-builder
@StepBuilder
protocol Banking {
  @Handle("account")
  mutating func open() -> Int
  @Handle("account", on: "to")
  mutating func deposit(to: Int, cents: Int)
  @Handle("account", on: "from")
  mutating func withdraw(from: Int, cents: Int)
}
// end snippet

/// Accounts by number, each a balance in cents, that lets a withdrawal past the balance through.
struct Bank: Banking, CustomStringConvertible {
  var balances: [Int: Int] = [:]

  mutating func open() -> Int {
    let account = balances.count + 1
    balances[account] = 0
    return account
  }

  mutating func deposit(to: Int, cents: Int) {
    balances[to, default: 0] += cents
  }

  mutating func withdraw(from: Int, cents: Int) {
    balances[from, default: 0] -= cents
  }

  /// Whether every balance is zero or more.
  var noneBelowZero: Bool { balances.values.allSatisfy { cents in cents >= 0 } }

  var description: String {
    balances.sorted { one, other in one.key < other.key }
      .map { account, cents in "account \(account) holds \(cents)" }
      .joined(separator: ", ")
  }
}

// snippet: cheatsheet-built-steps
func built() -> BankingSteps<Bank> {
  BankingSteps.steps { Bank() }
    .open()
    .deposit(cents: 1...100)  // a range, typed by the step, or any domain
    .withdraw(cents: 1...100)
    .invariant("never below zero") { bank in bank.noneBelowZero }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the cheatsheet shows the failure"))
struct CheatsheetStepsTests {
  // snippet: cheatsheet-built-check
  @Test func theBankKeepsItsBooks() async {
    await forAll(built()).check()
  }
  // end snippet

  @Test func theBankKeepsItsBooksPinned() async {
    // snippet: cheatsheet-built-pinned
    await forAll(built())
      .example(  // pasted
        BankingStep.open(),
        BankingStep.withdraw(from: BankingStep.account(1), cents: 1),
      )
      .check()
    // end snippet
  }
}
