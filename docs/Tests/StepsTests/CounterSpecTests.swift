// The counter in TLA+: the batched counter follows spec Counter, step by step, by its graph and by
// TLC traces. Its page's test runs each where TLC is given, `PROPTASTIC_TEST_TLC`.
import Counter
import Proptastic
import Testing

// snippet: counter-spec-steps
func counterSteps() -> Steps<BatchedCounter> {
  steps { BatchedCounter() }
    .step("increment") { counter in counter.increment() }
    .step("reset") { counter in counter.reset() }
}

/// The spec's variable, `i`: the counter's `get()`.
struct Count: Encodable {
  let i: UInt64
}

/// The spec, checked by TLC up to Max, 8.
func counterSpec() -> Spec<BatchedCounter> {
  spec(
    "Counter", variables: { counter in Count(i: counter.get()) },
    within: { counter in counter.get() <= 8 })
}
// end snippet

// snippet: big-counter-follows
/// The same spec, counting to a million: no graph, so TLC judges the
/// steps.
func bigCounterSpec() -> Spec<BatchedCounter> {
  spec(
    "BigCounter", variables: { counter in Count(i: counter.get()) },
    within: { counter in counter.get() <= 1_000_000 })
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct CounterSpecTests {
  // snippet: counter-spec-follows
  @Test func theCounterFollowsItsSpec() async {
    await forAll(counterSteps()).follows(counterSpec())
  }
  // end snippet

  // snippet: big-counter-check
  @Test func theCounterFollowsItsSpecPastTheGraph() async {
    await forAll(counterSteps()).follows(bigCounterSpec())
  }
  // end snippet
}
