import Foundation
import Testing

@testable import Proptastic

/// An account steps pay out of in two steps: `approve` checks the balance covers an amount and
/// keeps it for the thread that asked, then `take` takes what that thread was approved for. Each
/// step holds the account's lock, so no step sees another half done; but between the two, another
/// thread may take what was approved.
final class Account: @unchecked Sendable, CustomStringConvertible {
  private let lock = NSLock()
  private var balance: Int64
  private var approved: [ObjectIdentifier: Int64] = [:]

  init(_ balance: Int64 = 100) {
    self.balance = balance
  }

  var left: Int64 { lock.withLock { balance } }
  var description: String { "Account(\(left))" }

  func approve(_ amount: Int64) {
    lock.withLock { approved[ObjectIdentifier(Thread.current)] = balance >= amount ? amount : 0 }
  }

  func take() {
    lock.withLock { balance -= approved.removeValue(forKey: ObjectIdentifier(Thread.current)) ?? 0 }
  }

  func deposit(_ amount: Int64) {
    lock.withLock { balance += amount }
  }
}

/// What a step approves, takes or deposits.
func amounts() -> some Domain<Int64> {
  integers(Int64.self).atLeast(1).atMost(100)
}

/// Approvals and takings from an account of 100, which mustn't be overdrawn.
func approvals() -> Steps<Account> {
  steps { Account() }
    .step("approve", amounts()) { account, amount in account.approve(amount) }
    .step("take") { account in account.take() }
    .invariant("never overdrawn") { account in account.left >= 0 }
}

/// What `threaded`, seeded 0x5eed, reports.
func failures<S>(_ threaded: ThreadedProperty<S>) async -> [String] {
  let reports = Reports()
  await threaded.seed(0x5eed).check(reporting: Reporting { text in reports.add(text) })
  return reports.all
}

/// Reports, kept as they come.
final class Reports: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []

  func add(_ report: String) {
    lock.withLock { kept.append(report) }
  }

  var all: [String] { lock.withLock { kept } }
}

@Suite struct ThreadsTests {
  @Test func aRaceBetweenTwoStepsBreaksTheInvariantAndShrinksToAStepEach() async throws {
    let failure = try #require(await failures(forAll(approvals()).threads(2).tries(100)).first)
    #expect(
      failure.hasPrefix(
        """
        invariant "never overdrawn" broke after the threads' steps

        aRaceBetweenTwoStepsBreaksTheInvariantAndShrinksToAStepEach() failed after
        """), "\(failure)")
    #expect(
      failure.hasSuffix(
        """
          shrunk steps:
            thread 1        thread 2
            1. approve(1)
                            1. approve(100)
                            2. take()
            2. take()
          pin it:
            .example(
                thread([step("approve", 1 as Int64), step("take")]),
                thread([step("approve", 100 as Int64), step("take")]),
            )
            // typed pins come from @StepBuilder
        """), "\(failure)")
  }

  @Test func aPinnedExampleRunsOnEverySchedule() async {
    let pinned = forAll(approvals()).threads(2).tries(0)
      .example(
        thread([step("approve", 60 as Int64), step("take")]),
        thread([step("approve", 60 as Int64), step("take")]))
    let failure = await failures(pinned)
    #expect(failure.first?.hasPrefix("invariant \"never overdrawn\" broke") == true, "\(failure)")
  }
}

/// An error a step throws, saying what it is.
struct TooMuch: Error, CustomStringConvertible {
  let cents: Int64
  var description: String { "\(cents) is too much" }
}

/// A door a step waits at until the test opens it.
final class Door: @unchecked Sendable {
  let opened = DispatchSemaphore(value: 0)
}

@Suite struct ThreadsEndingsTests {
  @Test func aStepsOwnFailureNamesItsThread() async {
    let picky = steps { Account() }
      .step("withdraw", amounts()) { account, amount in
        #expect(amount < 50)
        account.deposit(-amount)
      }
    let failure = await failures(
      forAll(picky).threads(2).tries(0)
        .example(
          thread([step("withdraw", 1 as Int64)]),
          thread([step("withdraw", 1 as Int64), step("withdraw", 60 as Int64)])))
    #expect(
      failure.first?.hasPrefix(
        """
        Expectation failed: (amount → 60) < 50
        step 2 of thread 2 failed: withdraw(60)

        """) == true, "\(failure)")
    // Thread 2 waits for its turn as thread 1's step fails, and stops there, given back.
    let first = forAll(picky).threads(2).tries(0)
      .example(thread([step("withdraw", 60 as Int64)]), thread([step("withdraw", 1 as Int64)]))
    let once = await failures(first)
    #expect(
      once.first?.hasPrefix("Expectation failed: (amount → 60) < 50\nstep 1 of thread 1") == true)
    #expect(await Stuck.$after.withValue(.seconds(2)) { await failures(first) } == once)
  }

  @Test func howAStepEndedIsShownUnderIt() async {
    let deposits = steps { Account() }
      .step("deposit", amounts()) { account, amount in
        if amount > 50 { throw TooMuch(cents: amount) }
        try assume(amount > 1)
        account.deposit(amount)
      }
      .invariant("at most 100") { account in account.left <= 100 }
    let failure = await failures(
      forAll(deposits).threads(1).tries(0)
        .example(
          thread([
            step("deposit", 60 as Int64), step("deposit", 1 as Int64), step("deposit", 2 as Int64),
          ])))
    #expect(
      failure.first?.hasSuffix(
        """
          steps:
            thread 1
            1. deposit(60)
               → threw TooMuch: 60 is too much
            2. deposit(1)
               → skipped
            3. deposit(2)
        """) == true, "\(failure)")
  }

  @Test func aThreadThatDoesntComeBackIsStuckAndLeftRunning() async {
    let door = Door()
    let waits = steps { Account() }.step("wait") { _ in door.opened.wait() }
    let failure = await Stuck.$after.withValue(.milliseconds(300)) {
      await failures(
        forAll(waits).threads(2).tries(0).example(thread([step("wait")]), thread([step("wait")])))
    }
    door.opened.signal()
    door.opened.signal()
    #expect(
      failure.first?.hasPrefix(
        """
        thread 1 didn't come back to proptastic in 300 ms: it's waiting on something proptastic \
        doesn't schedule (a lock not from ProptasticSync, a semaphore, a sleep, another thread), \
        or it never ends. Take its locks from ProptasticSync. It's left running, holding the \
        state, as Swift can't stop a thread

        """) == true, "\(failure)")
  }

  @Test func aSeedGivesTheSameReportEveryTime() async {
    let pinned = forAll(approvals()).threads(2).tries(0)
      .example(
        first([step("approve", 1 as Int64)]),
        thread([step("approve", 60 as Int64), step("take")]),
        thread([step("approve", 60 as Int64), step("take")]))
    let first = await failures(pinned)
    #expect(
      first.first?.contains("    first\n    1. approve(1)\n    thread 1 ") == true, "\(first)")
    #expect(await failures(pinned) == first)
  }
}

/// Steps that do nothing: `pass`.
func passes() -> Steps<Account> {
  steps { Account() }.step("pass") { _ in }
}

/// Deposits into an account of 100, which is never overdrawn: steps on threads that pass.
func deposits() -> Steps<Account> {
  steps { Account() }
    .step("deposit", amounts()) { account, amount in account.deposit(amount) }
    .invariant("never overdrawn") { account in account.left >= 0 }
}

@Suite struct ThreadsPassTests {
  @Test func aPassSaysWhatItSearchedAndCheckedThenHowSureItIs() async {
    let (said, told) = (Reports(), Reports())
    let pinned = forAll(deposits()).threads(2).tries(2).seed(0x5eed)
      .example(thread([step("deposit", 1 as Int64)]), thread([step("deposit", 2 as Int64)]))
    await pinned.check(reporting: Reporting(say: said.add, tell: told.add))
    #expect(said.all.isEmpty)
    let lines = told.all.joined(separator: "\n").split(separator: "\n").map(String.init)
    let claim = lines.first ?? ""
    #expect(
      claim.hasPrefix("passed on 2 threads, 3 runs (every schedule with up to 2 preemptions: "),
      "\(lines)")
    #expect(
      claim.hasSuffix(
        ") · no deadlock · held \"never overdrawn\" · each fits an order of its steps, one at a "
          + "time"), "\(lines)")
    #expect(
      lines.dropFirst().first
        == "  how sure: 0 of 2 runs failed, so under 78% of runs drawn this way fail it (95% "
        + "confidence)")
  }
}

@Suite struct ThreadsSchedulesTests {
  /// The run `parts` pin of `steps` on `count` threads.
  func pinned(_ steps: Steps<Account>, _ parts: [Part], on count: Int) throws -> Threaded<Account> {
    try steps.pinned(parts, on: count)
  }

  @Test func eachBoundPlaysEveryScheduleWithinItAgain() throws {
    let run = try pinned(passes(), [thread([step("pass")]), thread([step("pass")])], on: 2)
    let searched = Searched(on: 2, holding: [])
    #expect(try passes().play(run, into: searched) == 6)
    #expect(searched.bounds == "every schedule with up to 2 preemptions: 2")
  }

  @Test func aTryPlaysAtMostAThousandSchedules() throws {
    let three = thread([step("pass"), step("pass"), step("pass")])
    let run = try pinned(passes(), [three, three, three, three], on: 4)
    let searched = Searched(on: 4, holding: [])
    #expect(try passes().play(run, into: searched) == 1000)
    #expect(searched.bounds == "every schedule with up to 1 preemption: 312")
  }

  @Test func aRunThatFinishesNoBoundClaimsOnlyTheSchedulesItRan() throws {
    let run = try pinned(passes(), Array(repeating: thread([step("pass")]), count: 7), on: 7)
    let searched = Searched(on: 7, holding: [])
    #expect(try passes().play(run, into: searched) == 1000)
    #expect(searched.bounds == "the first 1,000 schedules: 1,000")
  }

  @Test func aThreadIsKeptForTheNextScheduleButAStuckOne() {
    let pool = Hands()
    let hands = pool.hands(3)
    pool.kept(hands, left: [1])
    let again = pool.hands(1)
    #expect(pool.count == 1 && again[0] === hands[2])
    pool.kept([], left: [])
    #expect(pool.count == 1)
  }

  @Test func idleThreadsPastTheMostKeptEnd() throws {
    let pool = Hands(most: 2)
    let hands = pool.hands(4)
    // Each has run something and waits for more, so one retired ends only if it's woken: one still
    // starting would see it's retired without.
    let ran = DispatchSemaphore(value: 0)
    for hand in hands { hand.run { ran.signal() } }
    for _ in hands { ran.wait() }
    Thread.sleep(forTimeInterval: 0.05)
    pool.kept(hands, left: [])
    #expect(pool.count == 2)
    let ended = (0..<200).contains { _ in
      if hands[2].thread.isFinished && hands[3].thread.isFinished { return true }
      Thread.sleep(forTimeInterval: 0.01)
      return false
    }
    #expect(ended && !hands[0].thread.isFinished && !hands[1].thread.isFinished)
  }

  @Test func aScheduleGivesItsThreadsBack() throws {
    let pool = Hands()
    let run = try pinned(passes(), [thread([step("pass")]), thread([])], on: 2)
    _ = passes().scheduled(run, Explorer(bound: 0), pool: pool)
    #expect(pool.count == 2)
  }
}

/// A counter that keeps what it last counted for each thread, and counts on from there: on one
/// thread it counts as any counter does, but a thread that counted before counts on from its own
/// last count, missing another thread's since.
final class Cached: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0
  private var last: [ObjectIdentifier: Int] = [:]

  func add() -> Int {
    lock.withLock {
      let me = ObjectIdentifier(Thread.current)
      value = (last[me] ?? value) + 1
      last[me] = value
      return value
    }
  }
}

@Suite struct ThreadsAnswersTests {
  @Test func answersNoOrderGivesFailSayingWhatEachThreadSaw() async throws {
    let counts = steps { Cached() }.step("add") { cached in record(cached.add()) }
    let failure = try #require(await failures(forAll(counts).threads(2).tries(20)).first)
    #expect(
      failure.hasPrefix(
        """
        no order of the threads' steps, one at a time, gives what they saw
          they saw:       thread 1: add() → 1, add() → 2
                          thread 2: add() → 2
          one at a time:  add() → 1, then add() → 2, then add() → 3
          no two of the threads' steps overlapped, yet run again in that order they ended otherwise: they
          use something outside their state, such as what every run shares, a clock, a random number or the
          thread they run on

        """), "\(failure)")
    #expect(failure.contains("\n       → 2\n"), "\(failure)")
    #expect(
      failure.contains(".example(thread([step(\"add\"), step(\"add\")]), thread([step(\"add\")]))"))
  }
}

/// A counter that keeps its last count for each thread, as `Cached` does, compared and shown by
/// its count.
final class Tallied: @unchecked Sendable, Equatable, CustomStringConvertible {
  private let cached = Cached()
  private let lock = NSLock()
  private var count = 0

  var description: String { "Tallied(\(lock.withLock { count }))" }

  func add() {
    let counted = cached.add()
    lock.withLock { count = counted }
  }

  static func == (one: Tallied, other: Tallied) -> Bool {
    one.description == other.description
  }
}

@Suite struct ThreadsStatesTests {
  @Test func aLostUpdateShowsInTheStateEvenWithNoAnswers() async throws {
    let counts = steps { Tallied() }.step("add") { tallied in tallied.add() }
    let failure = try #require(await failures(forAll(counts).threads(2).tries(20)).first)
    #expect(
      failure.hasPrefix(
        """
        no order of the threads' steps, one at a time, gives what they saw
          they saw:          thread 1: add(), add()
                             thread 2: add()
          one at a time:     add(), then add(), then add(), and the state ends as Tallied(3)
          the threads left:  Tallied(2)
          no two of the threads' steps overlapped, yet run again in that order they ended otherwise: they
          use something outside their state, such as what every run shares, a clock, a random number or the
          thread they run on

        """), "\(failure)")
  }
}
