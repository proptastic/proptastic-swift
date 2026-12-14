import Foundation
import Synchronization
import Testing

@testable import Proptastic

/// Set in a test binary started to run with Swift's cooperative pool held but for one thread.
let heldPool = "PROPTASTIC_TEST_HELD_POOL"

/// Holds threads of Swift's cooperative pool until it's let go, as other work in a test process
/// can: a blocking wait on each, which only a synchronous function may make.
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

/// Where two checks' tries meet: each says it's there, then waits up to 2 seconds for the other,
/// so two checks that can't run at once never meet.
final class Meeting: Sendable {
  private let there = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]

  /// The try of the check on `side`, 0 or 1, is there: whether the other's came in time.
  func met(_ side: Int) -> Bool {
    there[side].signal()
    return there[1 - side].wait(timeout: .now() + .seconds(2)) == .success
  }
}

/// A child process that runs for half a second, waited for to its end: as a model's process or a
/// crash's replay is.
func waitedForAChild() -> Bool {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: "/bin/sh")
  process.arguments = ["-c", "sleep 0.5"]
  guard (try? process.run()) != nil else { return false }
  process.waitUntilExit()
  return process.terminationStatus == 0
}

/// What a check of one try reports, its try's code `body`.
func reportsOfOne(_ body: @escaping @Sendable () -> Bool) async -> [String] {
  let reports = Reports()
  await forAll(integers(Int8.self)).tries(1).seed(1)
    .check(reporting: Reporting { text in reports.add(text) }) { _ in #expect(body()) }
  return reports.all
}

@Suite struct PoolTests {
  @Test func checksThatBlockRunTogetherOnAPoolWithOneThreadFree() async throws {
    guard ProcessInfo.processInfo.environment[heldPool] != nil else {
      let ended = try await runAgain([heldPool: "1"])
      #expect(ended.status == 0, "\(ended.said)")
      return
    }
    let others = ProcessInfo.processInfo.activeProcessorCount - 1
    let holder = PoolHolder()
    holder.hold(others)
    while holder.held < others { try await Task.sleep(for: .milliseconds(10)) }
    let meeting = Meeting()
    async let child = reportsOfOne { waitedForAChild() }
    async let one = reportsOfOne { meeting.met(0) }
    async let other = reportsOfOne { meeting.met(1) }
    let (waited, met, metToo) = await (child, one, other)
    holder.letGo(others)
    #expect(waited.isEmpty && met.isEmpty && metToo.isEmpty, "\(waited) \(met) \(metToo)")
  }
}
