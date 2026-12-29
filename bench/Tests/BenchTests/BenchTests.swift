import Foundation
import Testing

/// How long the library takes to run a property: the scenarios every edition of proptastic times
/// under the same names, each run in a process of its own. `just bench` runs it, naming one
/// scenario in `BENCH` for each process; without it, as in a plain `swift test`, nothing's timed.
///
/// `first` is a process's first check, as a test run alone pays it; `after` is the median of the
/// checks after it. Both are at each property's own number of tries, or at `PROPTASTIC_TRIES`.
struct BenchTests {
  /// The fewest checks timed after the first, however long one takes.
  let fewest = 5

  /// How long a scenario is timed for, once its first check has run.
  let timed = Duration.seconds(1)

  @Test(.enabled(if: ProcessInfo.processInfo.environment["BENCH"] != nil))
  func timeOne() async throws {
    let name = ProcessInfo.processInfo.environment["BENCH"]
    let scenario = try #require(
      scenarios.first { scenario in scenario.name == name }, "no scenario is \(name ?? "")")
    let first = await once(scenario)
    let clock = ContinuousClock()
    let started = clock.now
    var after: [Duration] = []
    while !scenario.slow && (after.count < fewest || clock.now - started < timed) {
      after.append(await once(scenario))
    }
    after.sort()
    let median = after.isEmpty ? first : after[after.count / 2]
    print("bench: \(scenario.name) \(milliseconds(first)) \(milliseconds(median))")
  }

  func milliseconds(_ took: Duration) -> String {
    String(format: "%.3f", took / .milliseconds(1))
  }

  /// How long one check of `scenario` takes, which must end as the scenario says: a benchmark of
  /// a property that stopped failing, or started to, times something else. What it saved is
  /// deleted after, so the next check finds the failure again rather than replaying it.
  func once(_ scenario: Scenario) async -> Duration {
    let clock = ContinuousClock()
    var took = Duration.zero
    if scenario.fails {
      await withKnownIssue { took = await clock.measure { await scenario.check() } }
    } else {
      took = await clock.measure { await scenario.check() }
    }
    if let files = ProcessInfo.processInfo.environment["PROPTASTIC_DIR"] {
      let saved = URL(fileURLWithPath: files).appendingPathComponent("counterexamples")
      try? FileManager.default.removeItem(at: saved)
    }
    return took
  }
}
