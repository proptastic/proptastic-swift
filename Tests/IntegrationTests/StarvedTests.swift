import Foundation
import Testing

@testable import Proptastic

/// Set in a test binary started to run on a cooperative pool with only one thread left free.
let starved = "PROPTASTIC_TEST_STARVED_POOL"

/// A step that sleeps, whose wake needs a thread of the cooperative pool to come back.
func sleepers() -> Steps<Ticks> {
  steps { Ticks() }
    .step("sleep") { ticks in
      try await Task.sleep(for: .milliseconds(5))
      ticks.count += 1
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
      let ended = try await runAgain([starved: "1"])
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
