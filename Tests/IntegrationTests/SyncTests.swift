import ProptasticSync
import Testing

@testable import Proptastic

/// A count kept in an atomic, added to by a load and then a store: a step on another thread can
/// come between them, which only the points the atomic gives find.
final class Loaded: Sendable {
  let count = Atomic(0)

  func add() -> Int {
    let read = count.load(ordering: .relaxed)
    count.store(read + 1, ordering: .relaxed)
    return read + 1
  }
}

/// A count behind a lock that reads as `OSAllocatedUnfairLock`, taken by hand.
final class Unfair: Sendable {
  let lock = OSAllocatedUnfairLock()
  let held = OSAllocatedUnfairLock(initialState: 0)

  func add() -> Int {
    lock.lock()
    defer { lock.unlock() }
    return held.withLock { count in
      count += 1
      return count
    }
  }
}

@Suite struct SyncOnThreadsTests {
  @Test func anAtomicsLoadAndStoreArePointsNamedWhereTheyAre() async throws {
    let adds = steps { Loaded() }.step("add") { loaded in record(loaded.add()) }
    let pinned = forAll(adds).threads(2).tries(0)
      .example(thread([step("add")]), thread([step("add")]))
    let failure = try #require(await failures(pinned).first)
    #expect(failure.hasPrefix("no order of the threads' steps, one at a time, gives what they saw"))
    #expect(
      failure.contains("paused before it stores at IntegrationTests/SyncTests.swift:13"),
      "\(failure)")
  }

  @Test func anUnfairLockTakenByHandKeepsItsStepsWhole() async {
    let adds = steps { Unfair() }.step("add") { unfair in record(unfair.add()) }
    let pinned = forAll(adds).threads(2).tries(0)
      .example(thread([step("add")]), thread([step("add"), step("add")]))
    #expect(await failures(pinned).isEmpty)
  }
}
