import Foundation
@_spi(Points) import ProptasticSync
import Testing

@testable import Proptastic

@Suite struct AtomicTests {
  @Test func offAScheduleEachOperationIsTheStandardLibrarys() {
    let count = ProptasticSync.Atomic(5)
    #expect(count.load(ordering: .relaxed) == 5)
    count.store(6, ordering: .relaxed)
    #expect(count.exchange(7, ordering: .relaxed) == 6)
    #expect(count.compareExchange(expected: 7, desired: 8, ordering: .relaxed) == (true, 7))
    #expect(
      count.compareExchange(
        expected: 7, desired: 9, successOrdering: .relaxed, failureOrdering: .relaxed) == (false, 8)
    )
    #expect(count.weakCompareExchange(expected: 1, desired: 2, ordering: .relaxed) == (false, 8))
    #expect(count.weakCompareExchange(expected: 8, desired: 8, ordering: .relaxed) == (true, 8))
    #expect(count.wrappingAdd(Int.max, ordering: .relaxed) == (8, Int.min + 7))
    #expect(count.wrappingSubtract(Int.max, ordering: .relaxed) == (Int.min + 7, 8))
    #expect(count.add(2, ordering: .relaxed) == (8, 10))
    #expect(count.subtract(4, ordering: .relaxed) == (10, 6))
    #expect(count.bitwiseAnd(3, ordering: .relaxed) == (6, 2))
    #expect(count.bitwiseOr(5, ordering: .relaxed) == (2, 7))
    #expect(count.bitwiseXor(1, ordering: .relaxed) == (7, 6))
    #expect(count.min(4, ordering: .relaxed) == (6, 4))
    #expect(count.max(9, ordering: .relaxed) == (4, 9))
    let flag = ProptasticSync.Atomic(true)
    #expect(flag.logicalAnd(false, ordering: .relaxed) == (true, false))
    #expect(flag.logicalOr(true, ordering: .relaxed) == (false, true))
    #expect(flag.logicalXor(true, ordering: .relaxed) == (true, false))
    #expect(flag.logicalXor(true, ordering: .relaxed) == (false, true))
  }

  /// What `body`, run on a schedule, told it, each a verb at a line from `line` on, one a line.
  func told(from line: Int, _ body: () -> Void) -> [String] {
    let points = Scripted()
    Scheduling.$points.withValue(points, operation: body)
    return points.told.enumerated().map { index, said in
      said.replacingOccurrences(of: "\(#fileID):\(line + index)", with: "here")
    }
  }

  @Test func onAScheduleEachOperationIsAPointNamedByItsVerbAndPlace() {
    let count = ProptasticSync.Atomic(5)
    let told = told(from: #line + 1) {
      _ = count.load(ordering: .relaxed)
      count.store(6, ordering: .relaxed)
      count.exchange(7, ordering: .relaxed)
      _ = count.compareExchange(expected: 7, desired: 8, ordering: .relaxed)
      _ = count.weakCompareExchange(expected: 1, desired: 2, ordering: .relaxed)
      count.wrappingAdd(1, ordering: .relaxed)
      count.wrappingSubtract(1, ordering: .relaxed)
      count.add(1, ordering: .relaxed)
      count.subtract(1, ordering: .relaxed)
    }
    let verbs = [
      "loads", "stores", "exchanges", "compares and exchanges", "compares and exchanges", "adds",
      "subtracts", "adds", "subtracts",
    ]
    #expect(told == verbs.map { verb in verb + " at here" })
  }

  @Test func onAScheduleEachBitwiseOperationIsAPointToo() {
    let count = ProptasticSync.Atomic(5)
    let flag = ProptasticSync.Atomic(true)
    let told = told(from: #line + 1) {
      count.bitwiseAnd(1, ordering: .relaxed)
      count.bitwiseOr(1, ordering: .relaxed)
      count.bitwiseXor(1, ordering: .relaxed)
      count.min(1, ordering: .relaxed)
      count.max(1, ordering: .relaxed)
      flag.logicalAnd(true, ordering: .relaxed)
      flag.logicalOr(true, ordering: .relaxed)
      flag.logicalXor(true, ordering: .relaxed)
      _ = count.compareExchange(
        expected: 8, desired: 9, successOrdering: .relaxed, failureOrdering: .relaxed)
    }
    let verbs = [
      "ands", "ors", "xors", "takes the min", "takes the max", "ands", "ors", "xors",
      "compares and exchanges",
    ]
    #expect(told == verbs.map { verb in verb + " at here" })
  }
}

@Suite struct UnfairLockTests {
  @Test func offAScheduleItIsAPlainLock() {
    let lock = ProptasticSync.OSAllocatedUnfairLock(initialState: 1)
    #expect(lock.withLock { state in state + 1 } == 2)
    #expect(lock.withLockUnchecked { state in state } == 1)
    #expect(lock.withLock { _ in lock.withLockIfAvailable { state in state } } == nil)
    #expect(lock.withLockIfAvailableUnchecked { state in state } == 1)
    let plain = ProptasticSync.OSAllocatedUnfairLock()
    plain.lock()
    #expect(!plain.lockIfAvailable())
    plain.unlock()
    #expect(plain.lockIfAvailable())
    plain.unlock()
    #expect(throws: Broke.self) { try lock.withLock { _ in throw Broke() } }
    #expect(throws: Broke.self) { try lock.withLockIfAvailable { _ in throw Broke() } }
    #expect(throws: Broke.self) { try lock.withLockIfAvailableUnchecked { _ in throw Broke() } }
  }

  @Test func onAScheduleItsOwnLockIsTakenOnlyWhenTheScheduleGivesIt() {
    let plain = ProptasticSync.OSAllocatedUnfairLock()
    let points = Scripted()
    Scheduling.$points.withValue(points) {
      points.taken = .over
      plain.lock()
      points.unlocks = false
      plain.unlock()
      #expect(plain.lockIfAvailable())
      plain.unlock()
      points.taken = .busy
      #expect(!plain.lockIfAvailable())
      points.taken = .held
      plain.lock()
      points.unlocks = true
      plain.unlock()
      #expect(plain.lockIfAvailable())
    }
    // Taken on the schedule, its own lock is held too.
    #expect(!plain.lockIfAvailable())
    plain.unlock()
    #expect(points.told == ["lock", "unlock", "try", "unlock", "try", "lock", "unlock", "try"])
    #expect(plain.lockIfAvailable())
    plain.unlock()
  }

  @Test func aLockIsNamedByWhereItWasMade() {
    var locks = Locks()
    let made = ProptasticSync.OSAllocatedUnfairLock(uncheckedState: 0)
    #expect(locks.named(made.name) == "OSAllocatedUnfairLock made at \(#fileID):\(#line - 1)")
  }
}
