// The counter in TLA+: the counter against spec Counter's graph and against BigCounter by TLC
// traces, with its bug and fixed. Each runs where TLC is given, as CI's Linux job gives it.
import Foundation
import Testing

/// TLC's `tla2tools.jar`, where this run is given it: `PROPTASTIC_TEST_TLC`, handed to each
/// property as `PROPTASTIC_TLC`.
let tlc = ProcessInfo.processInfo.environment["PROPTASTIC_TEST_TLC"]

@Suite(.enabled(if: tlc != nil, "needs TLC: set PROPTASTIC_TEST_TLC to its tla2tools.jar"))
struct CounterSpecPagesTests {
  @Test func theRunsAreTheCounterInTLAPage() throws {
    try failures(
      "counter-spec",
      [
        withTLC("follows", "StepsTests.CounterSpecTests/theCounterFollowsItsSpec()"),
        withTLC(
          "past-the-graph", "StepsTests.CounterSpecTests/theCounterFollowsItsSpecPastTheGraph()"),
      ])
    try passes(
      "counter-spec-passes",
      [
        withTLC("fixed", "StepsTests.CounterSpecFixedTests/theCounterFollowsItsSpec()"),
        withTLC(
          "past-the-graph",
          "StepsTests.CounterSpecFixedTests/theCounterFollowsItsSpecPastTheGraph()"),
      ])
  }
}

/// The property `test`, captured as `name` at seed 0x5eed, with TLC.
func withTLC(_ name: String, _ test: String) -> Failing {
  Failing(name: name, test: test, seed: "0x5eed", under: ["PROPTASTIC_TLC": tlc ?? ""])
}
