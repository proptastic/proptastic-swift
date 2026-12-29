import Foundation
import Testing

@testable import Proptastic

/// A counter whose increment reads, suspends, then writes what it read and one more: another
/// task can come between, which only a point at the suspension finds.
final class Suspending: @unchecked Sendable {
  var value = 0

  func increment() async -> Int {
    let read = value
    await Task.yield()
    value = read + 1
    return value
  }
}

/// A bank whose withdrawal checks the balance, suspends to audit, then takes the money: a default
/// actor is reentrant, so two withdrawals can both pass the check.
actor Vault {
  var balance = 100

  func withdraw(_ amount: Int) async -> Bool {
    guard balance >= amount else { return false }
    await audit()
    balance -= amount
    return true
  }

  nonisolated func audit() async {
    await Task.yield()
  }
}

/// What a property on steps that await reports, run once from seed 0x5eed.
func reports<S>(_ stateful: StatefulProperty<S>) async -> [String] {
  let reports = Reports()
  await stateful.seed(0x5eed).check(reporting: Reporting { text in reports.add(text) })
  return reports.all
}

/// Steps that await, of one to six arguments, each adding its bits to the sum.
func awaitingSums() -> Steps<Int8> {
  let bit = integers(Int8.self).atLeast(0).atMost(1)
  let few = steps { Int8(0) }
    .step("one", bit) { sum, b1 in await adding(&sum, b1) }
    .step("two", bit, bit) { sum, b1, b2 in await adding(&sum, b1, b2) }
    .step("three", bit, bit, bit) { sum, b1, b2, b3 in await adding(&sum, b1, b2, b3) }
  let more = few.step("four", bit, bit, bit, bit) { sum, b1, b2, b3, b4 in
    await adding(&sum, b1, b2, b3, b4)
  }
  .step("five", bit, bit, bit, bit, bit) { sum, b1, b2, b3, b4, b5 in
    await adding(&sum, b1, b2, b3, b4, b5)
  }
  return more.step("six", bit, bit, bit, bit, bit, bit) { sum, b1, b2, b3, b4, b5, b6 in
    await adding(&sum, b1, b2, b3, b4, b5, b6)
  }
  .invariant("under 21") { sum in sum < 21 }
}

/// Adds `parts` to `sum`, after a suspension.
func adding(_ sum: inout Int8, _ parts: Int8...) async {
  await Task.yield()
  sum += parts.reduce(0, +)
}

@Suite struct AwaitingStepsTests {
  @Test func aStepThatAwaitsTakesEachArity() async {
    let one = 1 as Int8
    let pinned = forAll(awaitingSums()).tries(0)
      .example(
        step("one", one), step("two", one, one), step("three", one, one, one),
        step("four", one, one, one, one), step("five", one, one, one, one, one),
        step("six", one, one, one, one, one, one))
    let broke = await reports(pinned)
    #expect(broke.first?.hasPrefix("invariant \"under 21\" broke after step 6") == true, "\(broke)")
  }

  @Test func aThreadsStepsThatAwaitTakeTurnsWithAnothersAtEachStep() async throws {
    let increments = steps { Suspending() }
      .step("increment") { counter in record(await counter.increment()) }
    let pinned = forAll(increments).threads(2).tries(0)
      .example(thread([step("increment"), step("increment")]), thread([]))
    #expect(await failures(pinned).isEmpty)
  }

  @Test func aStepThatAwaitsIsTakenOneAtATimeAsAnyOther() async {
    let increments = steps { Suspending() }
      .step("increment") { counter in _ = await counter.increment() }
      .step("fail") { _ async throws in throw TooMuch(cents: 1) }
      .invariant("at most 2") { counter in counter.value <= 2 }
    let thrown = await reports(forAll(increments).tries(0).example(step("fail")))
    #expect(thrown.first?.hasPrefix("TooMuch: 1 is too much\nstep 1 threw: fail()") == true)
    let pinned = forAll(increments).tries(0)
      .example(step("increment"), step("increment"), step("increment"))
    let broke = await reports(pinned)
    #expect(
      broke.first?.hasPrefix("invariant \"at most 2\" broke after step 3") == true, "\(broke)")
  }

  @Test func anUpdateLostAcrossASuspensionIsFoundOnThreads() async throws {
    let increments = steps { Suspending() }
      .step("increment") { counter in record(await counter.increment()) }
    let pinned = forAll(increments).threads(2).tries(0)
      .example(thread([step("increment")]), thread([step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasPrefix(
        """
        no order of the threads' steps, one at a time, gives what they saw
          they saw:       thread 1: increment() → 1
                          thread 2: increment() → 1
        """), "\(failure)")
    #expect(await failures(pinned) == [failure])
  }

  @Test func aTaskPreemptedAtAnAwaitSaysItPausedThere() async throws {
    let increments = steps { Suspending() }
      .step("increment") { counter in record(await counter.increment()) }
    let pinned = forAll(increments).threads(2).tries(0)
      .example(thread([step("increment")]), thread([step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasSuffix(
        """
          steps:
            thread 1                  thread 2
            1. increment()
                 paused at an await
                                      1. increment()
                                         → 1
               → 1
        """), "\(failure)")
  }

  @Test func aTaskPausedBetweenItsStepsSaysNothingThere() async throws {
    let counts = steps { Suspending() }
      .step("increment") { counter in _ = await counter.increment() }
      .step("start") { counter in if counter.value == 0 { counter.value = 10 } }
      .step("check") { counter in #expect(counter.value != 11) }
    let pinned = forAll(counts).threads(2).tries(0)
      .example(thread([step("start"), step("check")]), thread([step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasSuffix(
        """
          steps:
            thread 1     thread 2
            1. start()
                         1. increment()
            2. check()
        """), "\(failure)")
  }

  @Test func aTaskPreemptedInItsSecondStepSaysItPausedThere() async throws {
    let increments = steps { Suspending() }
      .step("increment") { counter in record(await counter.increment()) }
      .step("noop") { _ in await Task.yield() }
    let pinned = forAll(increments).threads(2).tries(0)
      .example(thread([step("noop"), step("increment")]), thread([step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasSuffix(
        """
          steps:
            thread 1                  thread 2
            1. noop()
            2. increment()
                 paused at an await
                                      1. increment()
                                         → 1
               → 1
        """), "\(failure)")
  }

  @Test func aTaskDoneSaysNothingWhereAnotherGoesOn() async throws {
    let settings = steps { Suspending() }
      .step("noop") { _ in await Task.yield() }
      .step("set") { counter in counter.value = 1 }
      .step("check") { counter in #expect(counter.value == 0) }
    let pinned = forAll(settings).threads(3).tries(0)
      .example(thread([step("noop")]), thread([step("check")]), thread([step("set")]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasSuffix(
        """
          steps:
            thread 1    thread 2     thread 3
            1. noop()
                                     1. set()
                        1. check()
        """), "\(failure)")
  }

  @Test func aDefaultActorsReentrancyIsFoundOnThreads() async throws {
    let withdrawals = steps { Vault() }
      .step("withdraw") { vault in record(await vault.withdraw(60)) }
    let pinned = forAll(withdrawals).threads(2).tries(0)
      .example(thread([step("withdraw")]), thread([step("withdraw")]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.contains("thread 1: withdraw() → true"), "\(failure)")
    #expect(failure.contains("thread 2: withdraw() → true"), "\(failure)")
  }

  @Test func aStepsOwnFailureOnATaskNamesItsThread() async throws {
    let picky = steps { Suspending() }
      .step("increment") { counter in
        let value = await counter.increment()
        #expect(value < 2)
      }
    let pinned = forAll(picky).threads(2).tries(0)
      .example(thread([step("increment")]), thread([step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.contains("step 1 of thread 2 failed: increment()"), "\(failure)")
  }
}

/// A continuation no task resumes, and a door a step can wait at for real.
final class Blocked: @unchecked Sendable {
  let door = DispatchSemaphore(value: 0)

  /// Waits at the door until it's opened: a blocking wait, which Darwin refuses to make directly
  /// from an async context, so a step that awaits calls this.
  func block() {
    door.wait()
  }
}

@Suite struct AwaitingStuckTests {
  @Test func tasksThatAwaitWhatNothingGivesAreSaidToWaitAndLeftWaiting() async {
    let waits = steps { Blocked() }
      .step("wait") { _ in
        await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
      }
    let pinned = forAll(waits).threads(1).tries(0).example(thread([step("wait")]))
    let failure = await Stuck.$after.withValue(.milliseconds(300)) { await failures(pinned) }
    #expect(
      failure.first?.hasPrefix(
        "no thread's task went on in 300 ms: each left awaits something proptastic doesn't "
          + "schedule") == true, "\(failure)")
  }

  @Test func aJobThatNeverReturnsLeavesItsThread() async throws {
    let never = Blocked()
    let blocks = steps { never }
      .step("block") { never in
        await Task.yield()
        never.block()
      }
    let run = try blocks.pinned([thread([step("block")])], on: 1)
    let pool = Hands()
    let (scheduled, _) = await Stuck.$after.withValue(.milliseconds(300)) {
      await onAHand { blocks.scheduledOnTasks(run, Explorer(bound: 0), pool: pool) }
    }
    never.door.signal()
    let kept = pool.count
    #expect(kept == 0)
    guard case .stuck(let message)? = scheduled.ended else {
      Issue.record("not stuck: \(String(describing: scheduled.ended))")
      return
    }
    #expect(message.hasPrefix("thread 1's task didn't come back to proptastic in 300 ms"))
    #expect(!message.contains("Take its locks from ProptasticSync"))
  }

  @Test func aPointWithOtherTasksReadyThanBeforeEndsTheSchedule() async throws {
    let increments = steps { Suspending() }
      .step("increment") { counter in _ = await counter.increment() }
    let run = try increments.pinned([thread([step("increment")]), thread([])], on: 2)
    var explorer = Explorer(bound: 0)
    _ = explorer.pick(3, preempts: false)
    _ = explorer.next()
    let pool = Hands()
    let picked = explorer
    let (scheduled, _) = await onAHand { increments.scheduledOnTasks(run, picked, pool: pool) }
    #expect(scheduled.ended == .error(differently))
    #expect(pool.count == 1)
    // Its thread is free for the next schedule.
    let (next, _) = await Stuck.$after.withValue(.milliseconds(300)) {
      await onAHand { increments.scheduledOnTasks(run, Explorer(bound: 0), pool: pool) }
    }
    #expect(next.ended == nil)
  }
}

/// Holds the calling thread for 100 ms, longer than a tenth of the test's wait, so only a pick
/// counted as progress keeps the schedule from being stuck: a blocking wait, which Darwin refuses to make directly from
/// an async context, so a step that awaits calls this.
func holdOn() {
  Thread.sleep(forTimeInterval: 0.1)
}

/// A count of ticks, compared by its count.
final class Ticks: @unchecked Sendable, Equatable {
  var count = 0

  static func == (one: Ticks, other: Ticks) -> Bool {
    one.count == other.count
  }
}

@Suite struct AwaitingSchedulesTests {
  /// Ticks that suspend, one plain step beside them, and one taken only on a count of 5.
  func ticks() -> Steps<Suspending> {
    steps { Suspending() }
      .step("increment") { counter in record(await counter.increment()) }
      .step("read") { counter in record(counter.value) }
      .step("throw") { _ async throws in throw TooMuch(cents: 1) }
      .step("never") { counter in
        await Task.yield()
        counter.value += 100
      }
      .when { counter in counter.value == 5 }
  }

  @Test func aStepThatAwaitsPlaysEveryThreadOnTasksAndEachStepAndSuspensionIsAPoint() async throws {
    let steps = ticks()
    let run = try steps.pinned(
      [thread([step("increment"), step("read")]), thread([step("read")])], on: 2)
    let played = await onAHand { try? steps.play(run) }
    #expect(played == 14)
  }

  @Test func howAStepThatAwaitsEndedIsShownUnderIt() async throws {
    let steps = ticks().invariant("at most 1") { counter in counter.value <= 1 }
    let pinned = forAll(steps).threads(1).tries(0)
      .example(thread([step("throw"), step("never"), step("increment"), step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.contains("1. throw()\n       → threw TooMuch: 1 is too much\n"), "\(failure)")
    #expect(failure.contains("2. never()\n       → skipped\n"), "\(failure)")
    let skipped = ticks().invariant("never taken") { counter in counter.value < 100 }
    let never = forAll(skipped).threads(1).tries(0).example(thread([step("never")]))
    #expect(await failures(never).isEmpty)
  }

  @Test func aScheduleWaitsForATaskOutsideItUntilEveryThreadIsDone() async throws {
    let sleeps = steps { Ticks() }
      .step("tick") { ticks in ticks.count += 1 }
      .step("sleep") { ticks in
        try await Task.sleep(for: .milliseconds(20))
        ticks.count += 1
      }
    let run = try sleeps.pinned([thread([step("tick")]), thread([step("sleep")])], on: 2)
    // The sleep ends once a thread is free to resume it: on a busy machine, that has taken longer
    // than the 10 seconds a schedule waits.
    let (scheduled, _) = await Stuck.$after.withValue(.seconds(60)) {
      await onAHand { sleeps.scheduledOnTasks(run, Explorer(bound: 0), pool: Hands()) }
    }
    #expect(scheduled.calls.count == 2 && scheduled.ended == nil)
  }

  @Test func aScheduleThatGoesOnLongerThanTheWaitIsntStuck() async {
    let sleeps = steps { Ticks() }
      .step("sleep") { ticks in
        for _ in 0..<8 {
          holdOn()
          await Task.yield()
        }
        ticks.count += 1
      }
    let pinned = forAll(sleeps).threads(1).tries(0).example(thread([step("sleep")]))
    let failure = await Stuck.$after.withValue(.milliseconds(400)) { await failures(pinned) }
    #expect(failure.isEmpty, "\(failure)")
  }

  @Test func tasksWaitingForWhatNothingGivesLeaveNoThread() async throws {
    let waits = steps { Blocked() }
      .step("wait") { _ in
        await withCheckedContinuation { (_: CheckedContinuation<Void, Swift.Never>) in }
      }
    let run = try waits.pinned([thread([step("wait")])], on: 1)
    let pool = Hands()
    _ = await Stuck.$after.withValue(.milliseconds(200)) {
      await onAHand { waits.scheduledOnTasks(run, Explorer(bound: 0), pool: pool) }
    }
    #expect(pool.count == 1)
  }

  @Test func aStepThatAwaitsBesideOnesThatDontStillPlaysOnTasks() async throws {
    let mixed = steps { Suspending() }
      .step("increment") { counter in record(await counter.increment()) }
      .step("read") { counter in record(counter.value) }
    let pinned = forAll(mixed).threads(2).tries(0)
      .example(thread([step("increment")]), thread([step("increment")]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.hasPrefix("no order of the threads' steps"), "\(failure)")
  }

  @Test func aStepThatAwaitsIsGivenItsThreadBack() async throws {
    let pool = Hands()
    let counter = await onAHand {
      var counter = Suspending()
      try? waited({ (counter: inout Suspending) in _ = await counter.increment() }, pool: pool)(
        &counter)
      return counter
    }
    #expect(counter.value == 1 && pool.count == 1)
  }
}

/// Accounts, each its place in `balances`.
struct Ledger {
  var balances: [Int64] = []
}

/// The accounts a ledger's steps open.
let ledgerAccounts = handles("account", of: Int.self)

/// Accounts a step that awaits withdraws from, opened by a step that doesn't.
func awaitingLedger() -> Steps<Ledger> {
  steps { Ledger() }
    .step("open") { ledger in
      ledger.balances.append(0)
      ledgerAccounts.keep(ledger.balances.count - 1)
    }
    .step("withdraw", ledgerAccounts, amounts()) { ledger, account, amount in
      await Task.yield()
      ledger.balances[account] -= amount
    }
    .invariant("no balance below zero") { ledger in
      ledger.balances.allSatisfy { amount in amount >= 0 }
    }
}

@Suite struct AwaitingHandlesTests {
  @Test func aStepThatAwaitsWhoseHandleIsntKeptIsSkipped() async {
    let pinned = forAll(awaitingLedger()).tries(0)
      .example(
        step("withdraw", handle("account", 1), 5 as Int64), step("open"),
        step("withdraw", handle("account", 1), 6 as Int64))
    let failure = await reports(pinned)
    #expect(
      failure.first?.hasPrefix(
        "invariant \"no balance below zero\" broke after step 2: withdraw(account1, 6)") == true,
      "\(failure)")
  }
}
