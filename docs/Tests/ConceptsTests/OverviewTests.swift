// The overview page: an example test that passes over a bug, and a property.
import Bank
import Proptastic
import Testing

@Suite struct OverviewTests {
  // snippet: an-example-test
  @Test func aTransferOf100KeepsTheTotal() {
    var bank = BankWithAFee()
    bank.open("alice", 1000)
    bank.open("bob", 0)
    bank.transfer(from: "alice", to: "bob", amount: 100)
    #expect(bank.total == 1000)
  }
  // end snippet

  // snippet: sort-keeps-size
  @Test func sortKeepsSize() async {
    await forAll(lists(integers()))
      .example([0, 0])
      .check { xs in #expect(xs.sorted().count == xs.count) }
  }
  // end snippet
}
