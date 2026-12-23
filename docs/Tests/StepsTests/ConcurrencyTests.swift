// "Concurrency": an account whose withdrawal checks, lets go of its lock, then takes, raced on two
// threads, and its fix.
import Proptastic
import ProptasticSync
import SharedAccount
import Testing

// snippet: concurrency-tests
@Suite struct SharedAccountTests {
  @Test func aWithdrawalTheBalanceCoversIsTaken() {
    let account = SharedAccount(100, lock: Mutex(()))
    #expect(account.withdraw(60))
    #expect(account.balance == 40)
  }

  @Test func aWithdrawalPastTheBalanceIsRefused() {
    let account = SharedAccount(100, lock: Mutex(()))
    #expect(account.withdraw(60))
    #expect(!account.withdraw(60))
    #expect(account.balance == 40)
  }
}
// end snippet

// snippet: concurrency-steps
/// Steps on an account that `open` makes, guarded by `lock`.
func anAccount<A: Account>(
  _ open: @escaping @Sendable (consuming Mutex<Void>) -> A
) -> Steps<A> {
  steps { open(lock("account")) }
    .step("deposit", amounts()) { account, amount in account.deposit(amount) }
    .step("withdraw", amounts(), take: withdraw)
}

/// A withdrawal, recording whether the account paid it.
func withdraw<A: Account>(_ account: inout A, _ amount: Int) {
  record(account.withdraw(amount))
}
// end snippet

// snippet: concurrency-model
/// What an account should do, for one thread at a time.
final class PlainAccount: Account, @unchecked Sendable {
  private(set) var balance: Int

  init(_ balance: Int) { self.balance = balance }

  func deposit(_ amount: Int) { balance += amount }

  func withdraw(_ amount: Int) -> Bool {
    guard balance >= amount else { return false }
    balance -= amount
    return true
  }
}

/// The account, or its model.
final class Opened: Account {
  private let account: any Account

  init(_ account: any Account) { self.account = account }

  func deposit(_ amount: Int) { account.deposit(amount) }
  func withdraw(_ amount: Int) -> Bool { account.withdraw(amount) }
  var balance: Int { account.balance }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct ConcurrencyTests {
  // snippet: concurrency-check
  @Test func withdrawalsAtOnceKeepTheBooks() async {
    await forAll(anAccount { lock in SharedAccount(100, lock: lock) })
      .threads(2)
      .check()
  }
  // end snippet

  // snippet: concurrency-first
  @Test func withdrawalsFromAnEmptyAccountKeepTheBooks() async {
    await forAll(anAccount { lock in SharedAccount(0, lock: lock) })
      .threads(2)
      .check()
  }
  // end snippet

  // snippet: concurrency-pinned
  @Test func withdrawalsAtOnceKeepTheBooksPinned() async {
    await forAll(anAccount { lock in SharedAccount(100, lock: lock) })
      .threads(2)
      .example(thread([step("withdraw", 60)]), thread([step("withdraw", 60)]))
      .tries(0)
      .check()
  }
  // end snippet

  // snippet: concurrency-follows
  @Test func withdrawalsAtOnceFollowAPlainAccount() async {
    await forAll(anAccount { lock in Opened(TrustingAccount(100, lock: lock)) })
      .threads(2)
      .follows { Opened(PlainAccount(100)) }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct ConcurrencyPassesTests {
  // snippet: concurrency-follows-fixed
  @Test func theFixFollowsAPlainAccount() async {
    await forAll(anAccount { lock in Opened(HeldAccount(100, lock: lock)) })
      .threads(2)
      .follows { Opened(PlainAccount(100)) }
  }
  // end snippet

  // snippet: concurrency-fixed
  @Test func theFixKeepsTheBooks() async {
    await forAll(anAccount { lock in HeldAccount(100, lock: lock) })
      .threads(2)
      .example(thread([step("withdraw", 60)]), thread([step("withdraw", 60)]))
      .check()
  }
  // end snippet
}
