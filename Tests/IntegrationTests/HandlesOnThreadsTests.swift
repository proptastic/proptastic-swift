import Foundation
import Testing

@testable import Proptastic

/// Accounts behind one lock of proptastic's, which a withdrawal takes only to read the balance and
/// again to set it: two withdrawals on threads can both pass the check, as each take is a point.
final class Vaults: @unchecked Sendable {
  private let lock = Proptastic.lock("vaults")
  private var balances: [Int64] = []

  var all: [Int64] { lock.withLock { _ in balances } }

  func open(_ cents: Int64) -> Int {
    lock.withLock { _ in
      balances.append(cents)
      return balances.count - 1
    }
  }

  func withdraw(_ cents: Int64, from account: Int) -> Bool {
    let enough = lock.withLock { _ in balances[account] >= cents }
    guard enough else { return false }
    lock.withLock { _ in balances[account] -= cents }
    return true
  }
}

/// A count, kept whole across threads.
final class Counter: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0

  func add() { lock.withLock { value += 1 } }
  var count: Int { lock.withLock { value } }
}

/// The accounts steps on threads open and withdraw from.
let vaults = handles("vault", of: Int.self)

/// Opening an account with 100, and withdrawing from one an amount up to its balance, the
/// balance read from the state as the step is drawn.
func vaultSteps() -> Steps<Vaults> {
  steps { Vaults() }
    .step("open") { bank in vaults.keep(bank.open(100)) }
    .step("withdraw", vaults, integers(Int64.self).atLeast(60).atMost(60)) { bank, account, cents in
      record(bank.withdraw(cents, from: account))
    }
    .invariant("never below zero") { bank in bank.all.allSatisfy { cents in cents >= 0 } }
}

@Suite struct HandlesOnThreadsTests {
  @Test func stepsOnThreadsDrawTheHandlesTheFirstStepsKept() async throws {
    let pinned = forAll(vaultSteps()).threads(2).tries(0)
      .example(
        first([step("open")]), thread([step("withdraw", handle("vault", 1), 60 as Int64)]),
        thread([step("withdraw", handle("vault", 1), 60 as Int64)]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.hasPrefix("invariant \"never below zero\" broke"), "\(failure)")
    #expect(failure.contains("first\n    1. open()"), "\(failure)")
    #expect(failure.contains("withdraw(vault1, 60)"), "\(failure)")
  }

  @Test func aRunOnThreadsIsDrawnFromWhatItsFirstStepsDidAndShrunk() async throws {
    let failure = try #require(await failures(forAll(vaultSteps()).threads(2).tries(100)).first)
    #expect(failure.hasPrefix("invariant \"never below zero\" broke"), "\(failure)")
    #expect(
      failure.contains(
        """
        .example(
                first([step("open")]),
                thread([step("withdraw", handle("vault", 1), 60 as Int64)]),
                thread([step("withdraw", handle("vault", 1), 60 as Int64)]),
            )
        """), "\(failure)")
  }

  @Test func aStepWhoseHandleIsntKeptIsSkippedOnItsThread() async {
    let pinned = forAll(vaultSteps()).threads(1).tries(0)
      .example(thread([step("withdraw", handle("vault", 1), 60 as Int64)]))
    #expect(await failures(pinned).isEmpty)
  }

  @Test func aStepDrawsFromTheStateTheFirstStepsLeft() async throws {
    let spends = steps { Vaults() }
      .step("open") { bank in _ = bank.open(100) }
      .step("spend", fromState { (bank: Vaults) in 1...bank.all.count }) { bank, count in
        #expect(count <= bank.all.count)
      }
      .when { bank in !bank.all.isEmpty }
    let failed = await failures(forAll(spends).threads(2).tries(30))
    #expect(failed.isEmpty, "\(failed)")
  }

  @Test func eachScheduleTakesTheFirstStepsOnceOnTheStateItBegan() async throws {
    let (made, opened) = (Counter(), Counter())
    let counted = steps { () -> Vaults in
      made.add()
      return Vaults()
    }
    .step("open") { bank in
      opened.add()
      vaults.keep(bank.open(100))
    }
    .step("withdraw", vaults, integers(Int64.self).atLeast(1).atMost(1)) { bank, account, cents in
      _ = bank.withdraw(cents, from: account)
    }
    // One first step, an open, drawn as the first schedule takes it; then no more.
    let run = Threaded<Vaults>(
      lent: Source.replay(try Choices(parsing: "1/1 0/1 0/1 0/1")), count: 1)
    let played = await onAHand { (try? counted.play(run)) ?? 0 }
    #expect(played == 3 && made.count == 3 && opened.count == 3)
    #expect(run.first.count == 1 && run.threads.map(\.count) == [0] && run.lent == nil)
  }
}
