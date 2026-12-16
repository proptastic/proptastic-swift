// "Stateful testing": steps by hand, from the state, from a protocol, and with values a step
// makes. Each fails on purpose: its page shows the failure.
import Proptastic
import Stateful
import Testing

// snippet: stateful-the-bank
func theBank() -> Steps<Accounts> {
  steps { Accounts() }
    .step("deposit", people(), amounts()) { books, to, cents in
      books.deposit(to: to, amount: cents)
    }
    .step("withdraw", people(), amounts()) { books, from, cents in
      books.withdraw(from: from, amount: cents)
    }
    .step("transfer", people(), people(), amounts()) { books, from, to, cents in
      books.transfer(from: from, to: to, amount: cents)
    }
    .when { books in books.bank.total > 0 }
    .invariant("money is conserved") { books in books.moneyIsConserved }
    .invariant("no balance goes below zero") { books in books.noneBelowZero }
}
// end snippet

// snippet: stateful-from-state
func aPurse() -> Steps<Purse> {
  let covered = fromState { (purse: Purse) in
    integers().atLeast(1).atMost(purse.balance)
  }
  return steps { Purse() }
    .step("deposit", amounts()) { purse, amount in purse.deposit(amount) }
    .step("withdraw", covered, take: withdraw)
    .when { purse in purse.balance > 0 }
}

/// A withdrawal the purse covers, which it must pay.
func withdraw(_ purse: inout Purse, _ amount: Int) {
  let paid = purse.withdraw(amount)
  #expect(paid, "a covered withdrawal is paid")
}
// end snippet

// snippet: stateful-built
func theBuiltBank() -> BankingSteps<Accounts> {
  BankingSteps.steps { Accounts() }
    .deposit(to: people(), amount: amounts())
    .withdraw(from: people(), amount: amounts())
    .transfer(from: people(), to: people(), amount: amounts())
    .when { accounts in accounts.bank.total > 0 }
    .invariant("money is conserved") { accounts in accounts.moneyIsConserved }
    .invariant("no balance goes below zero") { accounts in
      accounts.noneBelowZero
    }
}
// end snippet

// snippet: stateful-handles
func theBranch() -> Steps<Branch> {
  let accounts = handles("account", of: Int.self)
  return steps { Branch() }
    .step("open") { branch in accounts.keep(branch.open()) }
    .step("deposit", accounts, amounts()) { branch, account, cents in
      branch.deposit(account, amount: cents)
    }
    .step(
      "transfer", accounts, accounts, amounts()
    ) { branch, from, to, cents in
      branch.transfer(from: from, to: to, amount: cents)
    }
    .step("close", accounts) { branch, account in
      branch.close(account)
      accounts.drop(account)
    }
    .invariant("money is conserved") { branch in branch.moneyIsConserved }
}
// end snippet

// snippet: stateful-operations
func operations() -> some Domain<Operation> {
  oneOf(
    domain(people(), amounts()) { to, amount in
      Operation.deposit(to: to, amount: amount)
    },
    domain(people(), amounts()) { from, amount in
      Operation.withdrawal(from: from, amount: amount)
    },
    domain(people(), people(), amounts()) { from, to, amount in
      Operation.transfer(from: from, to: to, amount: amount)
    })
}

func theBankOfOperations() -> Steps<Accounts> {
  steps(Accounts.init, operations()) { accounts, operation in
    operation.apply(to: &accounts)
  }
  .invariant("no balance goes below zero") { accounts in
    accounts.noneBelowZero
  }
}
// end snippet

// snippet: stateful-handles-built
func theBuiltBranch() -> BranchingSteps<Branch> {
  let accounts = handles("account", of: Int.self)
  return BranchingSteps.steps { Branch() }
    .open()
    .deposit(amount: amounts())
    .transfer(amount: amounts())
    .step("close", accounts) { branch, account in
      branch.close(account)
      accounts.drop(account)
    }
    .invariant("money is conserved") { branch in branch.moneyIsConserved }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct StatefulTests {
  // snippet: stateful-check
  @Test func theBankKeepsItsBooks() async {
    await forAll(theBank()).check()
  }
  // end snippet

  // snippet: stateful-pinned
  @Test func theBankKeepsItsBooksPinned() async {
    await forAll(theBank())
      .example(
        step("deposit", "alice", 1),
        step("transfer", "alice", "bob", 1),
        step("withdraw", "alice", 1)
      )
      .tries(0)
      .check()
  }
  // end snippet

  // snippet: stateful-operations-check
  @Test func everyOperationKeepsTheBooks() async {
    await forAll(theBankOfOperations()).check()
  }
  // end snippet

  // snippet: stateful-from-state-check
  @Test func aWithdrawalThePurseCoversIsPaid() async {
    await forAll(aPurse()).check()
  }
  // end snippet

  @Test func theBuiltBankKeepsItsBooks() async {
    await forAll(theBuiltBank()).check()
  }

  // snippet: stateful-built-pinned
  @Test func theBuiltBankKeepsItsBooksPinned() async {
    await forAll(theBuiltBank())
      .example(
        // pasted from the failure, as it printed it
        BankingStep.deposit(to: "alice", amount: 1),
        BankingStep.transfer(from: "alice", to: "bob", amount: 1),
        BankingStep.withdraw(from: "alice", amount: 1),
      )
      .tries(0)
      .check()
  }
  // end snippet

  // snippet: stateful-handles-check
  @Test func accountsOpenedAsNeededKeepTheBooks() async {
    await forAll(theBranch()).check()
  }
  // end snippet

  // snippet: stateful-handles-pinned
  @Test func accountsOpenedAsNeededKeepTheBooksPinned() async {
    let account1 = handle("account", 1)
    await forAll(theBranch())
      .example(
        step("open"),
        step("deposit", account1, 1),
        step("transfer", account1, account1, 1)
      )
      .tries(0)
      .check()
  }
  // end snippet

  @Test func builtAccountsKeepTheBooks() async {
    await forAll(theBuiltBranch()).check()
  }

  // snippet: stateful-handles-built-pinned
  @Test func builtAccountsKeepTheBooksPinned() async {
    await forAll(theBuiltBranch())
      .example(
        BranchingStep.open(),  // pasted from the failure, as it printed it
        BranchingStep.deposit(BranchingStep.account(1), amount: 1),
        BranchingStep.transfer(
          from: BranchingStep.account(1),
          to: BranchingStep.account(1),
          amount: 1,
        ),
      )
      .tries(0)
      .check()
  }
  // end snippet

  // snippet: stateful-handles-by-name
  @Test func aStepByNameTakesTheSameReference() async {
    await forAll(theBuiltBranch())
      .example(
        BranchingStep.open(),
        BranchingStep.deposit(BranchingStep.account(1), amount: 1),
        BranchingStep.open(),
        step("close", BranchingStep.account(2)),
        BranchingStep.transfer(
          from: BranchingStep.account(1),
          to: BranchingStep.account(1),
          amount: 1,
        ),
      )
      .tries(0)
      .check()
  }
  // end snippet
}
