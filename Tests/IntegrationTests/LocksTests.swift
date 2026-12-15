import Foundation
import ProptasticSync
import Testing

@testable import Proptastic

/// Two accounts, each behind its own lock, and a ledger a move notes itself in when it's free.
final class Bank: @unchecked Sendable {
  let london = lock("London")
  let paris = lock("Paris")
  let ledger = lock("ledger")
  var moved = 0

  /// Takes the lock of the account money leaves, then the other's: two moves the other way round
  /// can each hold one and wait for the other.
  func move(fromLondon: Bool) {
    if fromLondon { move(london, paris) } else { move(paris, london) }
    _ = ledger.withLockIfAvailable { _ in moved += 0 }
  }

  private func move(_ from: borrowing Mutex<Void>, _ to: borrowing Mutex<Void>) {
    from.withLock { _ in to.withLock { _ in moved += 1 } }
  }
}

/// Moves between London and Paris.
func moves() -> Steps<Bank> {
  steps { Bank() }
    .step("move", booleans()) { bank, fromLondon in bank.move(fromLondon: fromLondon) }
}

/// A count read under its lock, then written under it again: a step on another thread can come
/// between, which only a point inside the step finds.
final class Halves: @unchecked Sendable {
  let lock = Proptastic.lock("count")
  let other = Proptastic.lock("other")
  var added = 0

  func add() -> Int {
    let read = lock.withLock { _ in added }
    return lock.withLock { _ in
      added = read + 1
      return added
    }
  }
}

@Suite struct LocksOnThreadsTests {
  @Test func twoLocksTakenInOppositeOrdersDeadlockNamingWhatEachHoldsAndWaitsFor() async throws {
    let pinned = forAll(moves()).threads(2).tries(0)
      .example(thread([step("move", true)]), thread([step("move", false)]))
    let failure = try #require(await failures(pinned).first)
    #expect(
      failure.hasPrefix(
        """
        deadlock: thread 1 holds "London", waits for "Paris"; thread 2 holds "Paris", waits for \
        "London"

        """), "\(failure)")
    #expect(
      failure.contains(
        """
            thread 1                              thread 2
            1. move(true)
                 locks "London"
                 paused before it takes "Paris"
                                                  1. move(false)
                                                       locks "Paris"
                                                       waits for "London"
                 waits for "Paris"
        """), "\(failure)")
    #expect(await failures(pinned) == [failure])
  }

  @Test func theThreadsOfADeadlockFinishTheirStepsAndGoBack() throws {
    let pool = Hands()
    let run = try moves().pinned(
      [thread([step("move", true)]), thread([step("move", false)])], on: 2)
    var explorer = Explorer(bound: 1)
    var endings: [Proptastic.Ended?] = []
    repeat {
      let (scheduled, back) = moves().scheduled(run, explorer, pool: pool)
      endings.append(scheduled.ended)
      explorer = back
    } while explorer.next()
    #expect(endings.contains { ended in if case .deadlock? = ended { true } else { false } })
    // The schedule with none, and one for each preemption at a point: before the second step's
    // takes and its try, and before the first step's, on whichever thread runs it.
    #expect(endings.count == 8)
    #expect(pool.count == 2)
  }

  @Test func aPointInsideAStepFindsAnUpdateLostBetweenTwoTakes() async throws {
    let adds = steps { Halves() }.step("add") { halves in record(halves.add()) }
    let pinned = forAll(adds).threads(2).tries(0).example(
      thread([step("add")]), thread([step("add")]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.hasPrefix("no order of the threads' steps, one at a time, gives what they saw"))
    #expect(
      failure.contains(
        """
            thread 1                              thread 2
            1. add()
                 locks and unlocks "count"
                 paused before it takes "count"
                                                  1. add()
                                                       locks and unlocks "count"
                                                       locks and unlocks
                                                     → 1
                 locks and unlocks
               → 1
        """), "\(failure)")
  }

  @Test func aStuckThreadThatComesBackWaitsForGoodAtItsNextPoint() async throws {
    let door = Door()
    let added = Door()
    let held = steps { Halves() }
      .step("hold") { halves in
        halves.lock.withLock { _ in door.opened.wait() }
        _ = halves.add()
        added.opened.signal()
      }
    let pinned = forAll(held).threads(1).tries(0).example(thread([step("hold")]))
    let failure = await Stuck.$after.withValue(.milliseconds(300)) { await failures(pinned) }
    #expect(failure.first?.hasPrefix("thread 1 didn't come back to proptastic in 300 ms") == true)
    // In the run and in each shrink of it, which was stuck too.
    for _ in 0..<10 { door.opened.signal() }
    #expect(added.staysShut())
  }

  /// A step that holds the count's lock, takes the other inside it, then waits at `door`; and one
  /// that adds to the count, then opens `added`.
  func holding(_ door: Door, _ added: Door) -> Steps<Halves> {
    steps { Halves() }
      .step("hold") { halves in
        halves.lock.withLock { _ in
          halves.other.withLock { _ in }
          door.opened.wait()
        }
      }
      .step("add") { halves in
        _ = halves.add()
        added.opened.signal()
      }
  }

  @Test func aThreadWaitingForAStuckOnesLockIsLeftWithIt() throws {
    let door = Door()
    let added = Door()
    let held = holding(door, added)
    let run = try held.pinned([thread([step("hold")]), thread([step("add")])], on: 2)
    // The schedule that goes on with thread 2 before thread 1 takes the other lock.
    var explorer = Explorer(bound: 1)
    _ = (explorer.pick(2, preempts: false), explorer.pick(2, preempts: true))
    _ = (explorer.pick(2, preempts: true), explorer.next())
    let pool = Hands()
    let (scheduled, _) = Stuck.$after.withValue(.milliseconds(300)) {
      held.scheduled(run, explorer, pool: pool)
    }
    guard case .stuck(let message)? = scheduled.ended else {
      Issue.record("not stuck: \(String(describing: scheduled.ended))")
      return
    }
    #expect(message.hasPrefix("thread 1 didn't come back"))
    let kept = pool.count
    #expect(kept == 0)
    door.opened.signal()
    #expect(added.staysShut())
  }

  @Test func aTaskAStepStartsIsOutsideTheSchedule() async throws {
    let spawns = steps { Halves() }
      .step("spawn") { halves in
        let done = Door()
        Task { [halves] in
          _ = halves.add()
          done.opened.signal()
        }
        done.opened.wait()
      }
      .invariant("never spawned") { halves in halves.added == 0 }
    let failure = try #require(
      await failures(forAll(spawns).threads(1).tries(0).example(thread([step("spawn")]))).first)
    #expect(failure.hasSuffix("    thread 1\n    1. spawn()"), "\(failure)")
  }

}

extension Door {
  /// Whether nothing opens it in 300 ms. A wait that blocks, which Darwin refuses to call from an
  /// async context directly, so an async test asks this.
  func staysShut() -> Bool {
    opened.wait(timeout: .now() + .milliseconds(300)) == .timedOut
  }
}
