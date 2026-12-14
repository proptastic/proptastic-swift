import Testing

@testable import Proptastic

/// A bank of accounts, each its place in `balances`, and those closed.
struct Bank {
  var balances: [Int64] = []
  var closed: Set<Int> = []
}

/// The accounts a bank's steps open.
let accounts = handles("account", of: Int.self)

/// A bank whose withdrawals aren't checked, so an account can go below zero.
func bank() -> Steps<Bank> {
  steps { Bank() }
    .step("open") { bank in
      bank.balances.append(0)
      accounts.keep(bank.balances.count - 1)
    }
    .step("deposit", accounts, cents()) { bank, account, cents in
      bank.balances[account] += cents
    }
    .step("withdraw", accounts, cents()) { bank, account, cents in
      bank.balances[account] -= cents
    }
    .invariant("no balance below zero") { bank in bank.balances.allSatisfy { cents in cents >= 0 } }
}

/// A bank that opens accounts two at a time, and closes them, a deposit into one closed failing.
func pairsOpened() -> Steps<Bank> {
  steps { Bank() }
    .step("openTwo") { bank in
      bank.balances += [0, 0]
      accounts.keep(bank.balances.count - 2)
      accounts.keep(bank.balances.count - 1)
    }
    .step("close", accounts) { bank, account in
      bank.closed.insert(account)
      accounts.drop(account)
    }
    .step("deposit", accounts, cents()) { bank, account, cents in
      #expect(!bank.closed.contains(account))
      bank.balances[account] += cents
    }
    .invariant("at most a dollar") { bank in bank.balances.allSatisfy { cents in cents <= 100 } }
}

@Suite struct HandlesTests {
  @Test func aHandleIsShownByTheStepThatKeptItAndPinnedByItsNumber() async throws {
    #expect(
      try await failure(forAll(bank())) == """
        invariant "no balance below zero" broke after step 2: withdraw(account1, 1)

        aHandleIsShownByTheStepThatKeptItAndPinnedByItsNumber() failed after 1 try (seed 0x5eed)
          shrunk steps:
            1. let account1 = open()
            2. withdraw(account1, 1)
          pin it:
            .example(step("open"), step("withdraw", handle("account", 1), 1 as Int64))
            // typed pins come from @StepBuilder
        """)
  }

  @Test func aPinnedHandleIsItsOwnRunsAndAStepWhoseHandleIsntKeptIsSkipped() async throws {
    let pinned = forAll(bank()).tries(0).example(
      step("withdraw", handle("account", 1), 5 as Int64), step("open"),
      step("withdraw", handle("account", 2), 5 as Int64),
      step("deposit", handle("account", 1), 5 as Int64),
      step("withdraw", handle("account", 1), 6 as Int64))
    #expect(
      try await failure(pinned) == """
        invariant "no balance below zero" broke after step 3: withdraw(account1, 6)

        aPinnedHandleIsItsOwnRunsAndAStepWhoseHandleIsntKeptIsSkipped() failed on example 1 of 1
          steps:
            1. let account1 = open()
            2. deposit(account1, 5)
            3. withdraw(account1, 6)
        """)
  }

  @Test func aStepThatKeepsSeveralSaysSoAndOneDroppedIsntDrawn() async throws {
    let pairs = pairsOpened()
    let pinned = forAll(pairs).tries(0).example(
      step("openTwo"), step("close", handle("account", 2)),
      step("deposit", handle("account", 2), 101 as Int64),
      step("deposit", handle("account", 1), 101 as Int64))
    #expect(
      try await failure(pinned).hasSuffix(
        """
          steps:
            1. openTwo()  // keeps account1, account2
            2. close(account2)
            3. deposit(account1, 101)
        """))
    #expect(await failures(forAll(pairs).tries(30)).allSatisfy { said in !said.hasPrefix("Exp") })
  }

  @Test func handlesOfOneNameHoldOneType() async throws {
    let numbers = handles("account", of: Int.self)
    let names = handles("account", of: String.self)
    let mixed = steps { 0 }
      .step("open") { _ in numbers.keep(1) }
      .step("use", names) { _, _ in }
    let pinned = forAll(mixed).tries(0).example(step("open"), step("use", handle("account", 1)))
    #expect(
      try await failure(pinned).hasPrefix(
        """
        proptastic: the handles "account" hold Int, and a step draws them as String: give each \
        name one type
        step 2 failed: use(account1)

        """))
  }

  @Test func handlesAreNamedAsAWordANumberCanFollow() async {
    let refused = { (name: String) in
      await failures(forAll(steps { 0 }.step("use", handles(name, of: Int.self)) { _, _ in }))
    }
    #expect(
      await refused("account1") == [
        "proptastic: handles are named as a word a number can follow, such as \"account\": "
          + "\"account1\""
      ])
    for word in ["a", "account", "open_", "a1b"] { #expect(isWord(word)) }
    for other in ["", "1a", "a-b", "a1", "é"] { #expect(!isWord(other)) }
  }

  @Test func aPinGivesAHandleWhereTheStepDrawsOne() async {
    #expect(
      await failures(forAll(bank()).example(step("deposit", 1, 5 as Int64))) == [
        """
        proptastic: step "deposit" takes (KeptHandle, Int64), and the example gives (Int, Int64): \
        write each argument as its type, such as 1 as Int64
        """
      ])
  }

  @Test func aPoolKeepsDropsAndTellsWhatAStepKept() throws {
    #expect(accounts.keep(5) == 5)
    let pool = Pool()
    let (kept, thrown) = pool.taking {
      accounts.keep(7)
      accounts.keep(8)
      accounts.keep(7)
      accounts.drop(7)
      handles("other", of: Int.self).drop(7)
    }
    #expect(thrown == nil)
    #expect(kept == [handle("account", 1), handle("account", 2), handle("account", 3)])
    #expect(pool.live("account") == [2])
    #expect(try pool.value(handle("account", 2), as: Int.self) == 8)
    #expect(try pool.value(handle("account", 1), as: Int.self) == nil)
    #expect(try pool.value(handle("account", 4), as: Int.self) == nil)
    let (none, skipped) = pool.taking { throw NotLive() }
    #expect(none.isEmpty && skipped is NotLive)
    #expect(handle("account", 2).description == "account2")
    #expect(Writer().source(handle("a\"b", 2))?.flat == #"handle("a\"b", 2)"#)
  }

  @Test func aTryDrawingAsItGoesTakesAtMostFiftyStepsSpannedAsAnyDrawn() throws {
    let every = steps { 0 }.step("count", accounts) { count, _ in count += 1 }
    let flags = Array(repeating: "1/1 0/0 0/0", count: 60).joined(separator: " ")
    let script = Script<Int>(lent: .replay(try Choices(parsing: flags)))
    try every.play(script)
    #expect(script.description == "50 steps")
    let source = Source.spanned(try Choices(parsing: "1/1 0/0 0/0 0/1").choices)
    try every.play(Script(lent: source))
    #expect(source.typed.spans.text == "draw[0,4){steps[0,4){step[0,3){argument[2,3)}}}")
  }
}
