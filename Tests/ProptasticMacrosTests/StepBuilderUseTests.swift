import Foundation
import ProptasticMacros
import Testing

@testable import Proptastic

/// A bank's steps, each a kind of method a step can be.
@StepBuilder
public protocol Banking {
  /// Labelled arguments.
  mutating func deposit(to account: String, amount: Int64)
  /// An unlabelled argument, a throw, and a result, dropped.
  mutating func withdraw(_ amount: Int64, from account: String) throws -> Int64
  /// No argument.
  mutating func close()
  /// The type's, not a step.
  static func opened() -> Self
}

/// A bank with one kind of account, that lets a withdrawal overdraw it.
struct Bank: Banking, CustomStringConvertible {
  var balances: [String: Int64] = [:]

  var description: String { balances.sorted { $0.key < $1.key }.description }

  mutating func deposit(to account: String, amount: Int64) {
    balances[account, default: 0] += amount
  }

  mutating func withdraw(_ amount: Int64, from account: String) throws -> Int64 {
    try assume(account != "nobody")
    balances[account, default: 0] -= amount
    return balances[account, default: 0]
  }

  mutating func close() {
    balances = [:]
  }

  static func opened() -> Self { Self() }
}

/// The bank's steps, each account `"alice"`, no account ever overdrawn.
func bank() -> BankingSteps<Bank> {
  let amounts = integers(Int64.self).atLeast(1).atMost(100)
  return BankingSteps.steps { Bank.opened() }
    .deposit(to: elements("alice"), amount: amounts)
    .withdraw(amounts, from: elements("alice"))
    .when { bank in !bank.balances.isEmpty }
    .close()
    .invariant("never overdrawn") { bank in bank.balances.values.allSatisfy { cents in cents >= 0 }
    }
}

/// What the stateful test of `stateful`, seeded 0x5eed, reports.
func reports<S>(_ stateful: StatefulProperty<S>) async -> [String] {
  let reports = Reports()
  await stateful.seed(0x5eed).check(reporting: Reporting { text in reports.add(text) })
  return reports.all
}

/// What the test of `threaded`, seeded 0x5eed, reports.
func reports<S>(_ threaded: ThreadedProperty<S>) async -> [String] {
  let reports = Reports()
  await threaded.seed(0x5eed).check(reporting: Reporting { text in reports.add(text) })
  return reports.all
}

/// What a check reports, kept.
final class Reports: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []
  func add(_ text: String) { lock.withLock { kept.append(text) } }
  var all: [String] { lock.withLock { kept } }
}

@Suite struct StepBuilderUseTests {
  @Test func aFailureOfTypedStepsPinsThemAsTheirFunctionsWithNoNote() async {
    let reported = await reports(forAll(bank()))
    #expect(
      reported == [
        """
        invariant "never overdrawn" broke after step 2: withdraw(2, "alice")

        aFailureOfTypedStepsPinsThemAsTheirFunctionsWithNoNote() failed after 5 tries (seed 0x5eed)
          shrunk steps:
            1. deposit("alice", 1)
            2. withdraw(2, "alice")    ← [(key: "alice", value: -1)]
          pin it:
            .example(
                BankingStep.deposit(to: "alice", amount: 1 as Int64),
                BankingStep.withdraw(2 as Int64, from: "alice"),
            )
        """
      ])
  }

  @Test func aTypedPinReplaysTheStepsItNames() async {
    let pinned = forAll(bank()).tries(0)
      .example(BankingStep.close(), BankingStep.withdraw(1, from: "nobody"))
      .example(BankingStep.deposit(to: "bob", amount: 3), BankingStep.withdraw(4, from: "bob"))
    #expect(
      await reports(pinned) == [
        """
        invariant "never overdrawn" broke after step 2: withdraw(4, "bob")

        aTypedPinReplaysTheStepsItNames() failed on example 2 of 2
          steps:
            1. deposit("bob", 3)
            2. withdraw(4, "bob")    ← [(key: "bob", value: -1)]
        """
      ])
  }

  @Test func aHandWrittenStepFollowsTheTypedOnesWithNoDetour() {
    let amounts = integers(Int64.self).atLeast(1).atMost(100)
    let built: BankingSteps<Bank> = BankingSteps.steps { Bank.opened() }
      .deposit(to: elements("alice"), amount: amounts)
      .step("audit") { bank in bank.balances["audit"] = 0 }
      .close()
    #expect(built.steps.kinds.map(\.name) == ["deposit", "audit", "close"])
  }
}

/// A shelf's steps, which await.
@StepBuilder
public protocol Shelving: AnyObject, Sendable {
  /// Takes `quantity` if the shelf holds enough, saying whether it did, after a suspension.
  func take(_ quantity: Int64) async
}

/// A shelf that checks it holds enough, then suspends before it takes: two takes at once can
/// both pass the check.
final class Shelf: Shelving, @unchecked Sendable {
  var held: Int64 = 100

  func take(_ quantity: Int64) async {
    guard held >= quantity else { return record(false) }
    await Task.yield()
    held -= quantity
    record(true)
  }
}

@Suite struct AwaitingStepBuilderUseTests {
  @Test func aFailureOfTypedStepsThatAwaitPinsThemAsTheirFunctions() async {
    let takes = ShelvingSteps.steps { Shelf() }.take(integers(Int64.self).atLeast(1).atMost(100))
    let reported = await reports(forAll(takes).threads(2))
    let failure = reported.first ?? ""
    #expect(reported.count == 1, "\(reported)")
    #expect(
      failure.hasSuffix(
        """
          pin it:
            .example(thread([ShelvingStep.take(1 as Int64)]), thread([ShelvingStep.take(100 as Int64)]))
        """), "\(failure)")
  }
}
