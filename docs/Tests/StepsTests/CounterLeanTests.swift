// The counter in Lean: the batched counter follows the Lean model of counting. Its page's test
// runs it where Lake has built the model.
import Counter
import Proptastic
import ProptasticMacros
import Testing

// The Lean model names it `Op`, and so does the test.
// swiftlint:disable type_name
// snippet: counter-lean-ops
/// What a test does to the counter, as the Lean model's `Op` reads it.
@Arbitrary
enum Op: String, Encodable {
  case increment = "INCREMENT"
  case reset = "RESET"
}

/// The count after each operation, as the counter says it.
func counts(_ ops: [Op]) -> [UInt64] {
  var counter = BatchedCounter()
  return ops.map { op in
    switch op {
    case .increment: counter.increment()
    case .reset: counter.reset()
    }
    return counter.get()
  }
}
// end snippet
// swiftlint:enable type_name

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct CounterLeanTests {
  // snippet: counter-lean-follows
  @Test func theCounterFollowsItsLeanModel() async {
    await forAll(lists(any(Op.self))).follows(lean("Counter"), counts)
  }
  // end snippet
}
