// "A bank account": one property built up in four steps. Step 2 fails on purpose, and runs only
// where its capture is taken (`DocsTests`), so `swift test` here passes.
import Bank
import Foundation
import Proptastic
import Testing

@Suite struct BankAccountTests {
  // snippet: step-1
  @Test func aTransferKeepsTheTotal() async {
    await forAll(balances(), balances(), amounts())
      .check { aliceHas, bobHas, amount in
        var bank = Bank()
        bank.open("alice", aliceHas)
        bank.open("bob", bobHas)
        let totalBefore = bank.total

        bank.transfer(from: "alice", to: "bob", amount: amount)

        #expect(bank.total == totalBefore)
      }
  }
  // end snippet

  // snippet: step-3
  @Test func transfersKeepTheTotal() async {
    await forAll(lists(transfers()).ofSize(atMost: 20)).check { transfers in
      var bank = Bank()
      bank.open("alice", 100)
      bank.open("bob", 100)
      let totalBefore = bank.total

      for transfer in transfers {
        transfer.apply(to: &bank)
      }

      #expect(bank.total == totalBefore)
    }
  }
  // end snippet

  // snippet: step-4
  @Test func noBalanceGoesBelowZero() async {
    await forAll(lists(requests()).ofSize(atMost: 20)).check { requests in
      var bank = Bank()
      bank.open("alice", 100)
      bank.open("bob", 100)

      for request in requests {
        request.apply(to: &bank)

        #expect(bank.balance("alice") >= 0)
        #expect(bank.balance("bob") >= 0)
      }
    }
  }
  // end snippet
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct BankWithAFeeTests {
  // snippet: step-2
  @Test func aTransferWithAFeeKeepsTheTotal() async {
    await forAll(balances(), balances(), amounts())
      .check { aliceHas, bobHas, amount in
        var bank = BankWithAFee()
        bank.open("alice", aliceHas)
        bank.open("bob", bobHas)
        let totalBefore = bank.total

        bank.transfer(from: "alice", to: "bob", amount: amount)

        #expect(bank.total == totalBefore)
      }
  }
  // end snippet
}

// snippet: balances-and-amounts
func balances() -> some Domain<Int> {
  integers().atLeast(0).atMost(1_000_000)
}

func amounts() -> some Domain<Int> {
  integers().atLeast(1).atMost(1_000_000)
}
// end snippet

// snippet: transfers
func transfers() -> some Domain<Transfer> {
  domain(people(), people(), smallAmounts(), into: Transfer.init)
}

func people() -> some Domain<String> {
  elements("alice", "bob")
}

func smallAmounts() -> some Domain<Int> {
  integers().atLeast(1).atMost(200)
}
// end snippet

// snippet: operations
func requests() -> some Domain<Request> {
  oneOf(deposits(), withdrawals(), transfers().map(Request.transfer))
}

func deposits() -> some Domain<Request> {
  domain(people(), smallAmounts(), into: Request.deposit)
}

func withdrawals() -> some Domain<Request> {
  domain(people(), smallAmounts(), into: Request.withdrawal)
}
// end snippet

/// Whether the properties that fail on purpose run: only in the child process their capture is
/// taken in.
let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
