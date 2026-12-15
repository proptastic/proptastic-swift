import Foundation
import Testing

@testable import Proptastic

/// Set in a test binary started to run a crowd of checks at once, alone.
let crowd = "PROPTASTIC_TEST_CROWD"

/// The threads this process has now, as Linux counts them.
func threadsNow() -> Int {
  let status = (try? String(contentsOfFile: "/proc/self/status", encoding: .utf8)) ?? ""
  let line = status.split(separator: "\n").first { line in line.hasPrefix("Threads:") } ?? ""
  return Int(line.dropFirst("Threads:".count).trimmingCharacters(in: .whitespaces)) ?? 0
}

/// The most threads this process has had, as seen whenever it's asked to look.
final class ThreadsSeen: @unchecked Sendable {
  private let lock = NSLock()
  private var most = 0

  /// Looks now.
  func look() {
    let now = threadsNow()
    lock.withLock { most = max(most, now) }
  }

  var peak: Int { lock.withLock { most } }
}

/// A step on each of two threads that looks at how many threads the process has.
func looking(_ seen: ThreadsSeen) -> ThreadedProperty<Account> {
  let looks = steps { Account() }.step("look") { _ in seen.look() }
  return forAll(looks).threads(2).tries(0).example(thread([step("look")]), thread([step("look")]))
}

@Suite struct CrowdTests {
  // Threads are counted from /proc, which only Linux has.
  #if os(Linux)
    @Test func aCrowdOfChecksAtOnceRunsOnABoundedCrowdOfThreads() async throws {
      guard ProcessInfo.processInfo.environment[crowd] != nil else {
        let ended = try await runAgain([crowd: "1"])
        #expect(ended.status == 0, "\(ended.said)")
        return
      }
      let cores = ProcessInfo.processInfo.activeProcessorCount
      let atOnce = max(4, cores)
      let before = threadsNow()
      let seen = ThreadsSeen()
      await withTaskGroup(of: Void.self) { group in
        for _ in 0..<(8 * atOnce) {
          group.addTask { _ = await failures(looking(seen)) }
        }
      }
      // Each check at once holds a thread and its two threads' own, beside the idle ones kept
      // and the cooperative pool's; without a bound, every check would start at once.
      let bound = 3 * atOnce + Hands.shared.most + cores + 16
      #expect(seen.peak - before <= bound, "\(seen.peak - before) threads over \(before)")
      #expect(Hands.shared.count <= Hands.shared.most)
    }
  #endif
}
