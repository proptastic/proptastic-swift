import ProptasticMacros
import Testing

@testable import Proptastic

/// Accounts a step opens and later steps use, each a kind of mark `@Handle` makes.
@StepBuilder
protocol Accounts {
  /// Keeps what it returns.
  @Handle("account") mutating func open() -> Int
  /// Draws one of its arguments.
  @Handle("account", on: "account") mutating func deposit(into account: Int, amount: Int64)
  /// Draws two.
  @Handle("account", on: "from", "to") mutating func transfer(from: Int, to: Int, amount: Int64)
  /// Draws one, and keeps what it returns.
  @Handle("account") @Handle("account", on: "from")
  mutating func split(from: Int) throws -> Int
}

/// Books of accounts, by number, whose transfers let one overdraw.
struct Books: Accounts {
  var balances: [Int64] = []

  mutating func open() -> Int {
    balances.append(0)
    return balances.count - 1
  }

  mutating func deposit(into account: Int, amount: Int64) {
    balances[account] += amount
  }

  mutating func transfer(from: Int, to: Int, amount: Int64) {
    balances[from] -= amount
    balances[to] += amount
  }

  mutating func split(from: Int) throws -> Int {
    try assume(balances[from] > 0)
    return open()
  }
}

/// The books' steps, no account ever overdrawn.
func books() -> AccountsSteps<Books> {
  let amounts = integers(Int64.self).atLeast(1).atMost(100)
  return AccountsSteps.steps { Books() }
    .open()
    .deposit(amount: amounts)
    .transfer(amount: amounts)
    .split()
    .invariant("never overdrawn") { books in books.balances.allSatisfy { cents in cents >= 0 } }
}

@Suite struct StepBuilderHandlesUseTests {
  @Test func aFailurePinsEachHandleByItsReference() async {
    let reported = await reports(forAll(books()))
    #expect(
      reported == [
        """
        invariant "never overdrawn" broke after step 3: transfer(account1, account2, 1)

        aFailurePinsEachHandleByItsReference() failed after 6 tries (seed 0x5eed)
          shrunk steps:
            1. let account1 = open()
            2. let account2 = open()
            3. transfer(account1, account2, 1)
          pin it:
            .example(
                AccountsStep.open(),
                AccountsStep.open(),
                AccountsStep.transfer(
                    from: AccountsStep.account(1),
                    to: AccountsStep.account(2),
                    amount: 1 as Int64,
                ),
            )
        """
      ])
  }

  @Test func aTypedPinsReferenceReplaysTheHandleItNames() async {
    let pinned = forAll(books()).tries(0)
      .example(AccountsStep.deposit(into: AccountsStep.account(1), amount: 1))
      .example(
        AccountsStep.open(), AccountsStep.split(from: AccountsStep.account(1)),
        AccountsStep.deposit(into: AccountsStep.account(1), amount: 5),
        AccountsStep.split(from: AccountsStep.account(1)),
        AccountsStep.transfer(from: AccountsStep.account(2), to: AccountsStep.account(1), amount: 2)
      )
    #expect(
      await reports(pinned) == [
        """
        invariant "never overdrawn" broke after step 4: transfer(account2, account1, 2)

        aTypedPinsReferenceReplaysTheHandleItNames() failed on example 2 of 2
          steps:
            1. let account1 = open()
            2. deposit(account1, 5)
            3. let account2 = split(account1)
            4. transfer(account2, account1, 2)
        """
      ])
  }
}
