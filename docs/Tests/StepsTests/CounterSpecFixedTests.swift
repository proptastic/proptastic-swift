// The counter in TLA+: the fixed counter follows spec Counter, by its graph and by TLC traces.
import CounterFixed
import Proptastic
import Testing

/// The fixed counter's steps.
private func fixedSteps() -> Steps<BatchedCounter> {
  steps { BatchedCounter() }
    .step("increment") { counter in counter.increment() }
    .step("reset") { counter in counter.reset() }
}

/// The spec's variable, `i`, of the fixed counter.
private struct FixedCount: Encodable {
  let i: UInt64
}

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct CounterSpecFixedTests {
  @Test func theCounterFollowsItsSpec() async {
    await forAll(fixedSteps())
      .follows(
        spec(
          "Counter", variables: { counter in FixedCount(i: counter.get()) },
          within: { counter in counter.get() <= 8 }))
  }

  @Test func theCounterFollowsItsSpecPastTheGraph() async {
    await forAll(fixedSteps())
      .follows(
        spec(
          "BigCounter", variables: { counter in FixedCount(i: counter.get()) },
          within: { counter in counter.get() <= 1_000_000 }))
  }
}
