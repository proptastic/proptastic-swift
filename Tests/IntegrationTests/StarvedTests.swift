import Foundation
import Synchronization
import Testing

@testable import Proptastic

/// Set in a test binary started to run on a cooperative pool with only one thread left free.
let starved = "PROPTASTIC_TEST_STARVED_POOL"

/// Holds every thread of Swift's cooperative pool but one until it's let go, as other work in a
/// test process can: a blocking wait on each, which only a synchronous function may make.
final class PoolHolder: Sendable {
  private let gate = DispatchSemaphore(value: 0)
  private let holding = Atomic(0)

  /// How many threads it holds.
  var held: Int { holding.load(ordering: .relaxed) }

  /// Holds `count` of the pool's threads.
  func hold(_ count: Int) {
    for _ in 0..<count {
      Task.detached { [self] in block() }
    }
  }

  /// Holds the calling thread until let go.
  private func block() {
    holding.add(1, ordering: .relaxed)
    gate.wait()
  }

  /// Lets go of `count` threads.
  func letGo(_ count: Int) {
    for _ in 0..<count { gate.signal() }
  }
}

/// A step that sleeps, whose wake needs a thread of the cooperative pool to come back.
func sleepers() -> Steps<Ticks> {
  steps { Ticks() }
    .step("sleep") { ticks in
      try await Task.sleep(for: .milliseconds(5))
      ticks.count += 1
    }
}

/// Where two checks' steps meet: each says it's there, then waits up to 2 seconds for the other,
/// so two checks that can't run at once never meet.
final class Meeting: Sendable {
  private let there = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]

  /// The step of the check on `side`, 0 or 1, is there: whether the other's came in time.
  func met(_ side: Int) -> Bool {
    there[side].signal()
    return there[1 - side].wait(timeout: .now() + .seconds(2)) == .success
  }
}

/// A step that awaits, then meets the other check's at `meeting`, from `side`.
func meeting(_ meeting: Meeting, from side: Int) -> StatefulProperty<Ticks> {
  let meets = steps { Ticks() }
    .step("meet") { _ in
      await Task.yield()
      #expect(meeting.met(side))
    }
  return forAll(meets).tries(0).example(step("meet"))
}

/// Steps that sleep, on one of two threads: the timers of two would wake in no set order.
func sleepingOnThreads() -> ThreadedProperty<Ticks> {
  forAll(sleepers()).threads(2).tries(0)
    .example(thread([step("sleep"), step("sleep")]), thread([]))
}

@Suite struct StarvedTests {
  @Test func checksOfStepsThatAwaitRunTogetherOnAPoolWithOneThreadFree() async throws {
    guard ProcessInfo.processInfo.environment[starved] != nil else {
      let ended = try runAgain([starved: "1"])
      #expect(ended.status == 0, "\(ended.said)")
      return
    }
    let others = ProcessInfo.processInfo.activeProcessorCount - 1
    let holder = PoolHolder()
    holder.hold(others)
    while holder.held < others { try await Task.sleep(for: .milliseconds(10)) }
    let place = Meeting()
    let (threaded, one, other) = await Stuck.$after.withValue(.seconds(2)) {
      async let threaded = failures(sleepingOnThreads())
      async let one = reports(meeting(place, from: 0))
      async let other = reports(meeting(place, from: 1))
      return await (threaded, one, other)
    }
    holder.letGo(others)
    #expect(threaded.isEmpty && one.isEmpty && other.isEmpty, "\(threaded) \(one) \(other)")
  }
}
