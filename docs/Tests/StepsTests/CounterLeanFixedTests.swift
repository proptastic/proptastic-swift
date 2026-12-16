// The counter in Lean: the fixed counter follows the Lean model of counting.
import CounterFixed
import Proptastic
import Testing

/// The count after each operation, as the fixed counter says it.
private func fixedCounts(_ ops: [Op]) -> [UInt64] {
  var counter = BatchedCounter()
  return ops.map { op in
    switch op {
    case .increment: counter.increment()
    case .reset: counter.reset()
    }
    return counter.get()
  }
}

@Suite(.enabled(if: failingOnPurpose, "its page shows what it prints, run by its test"))
struct CounterLeanFixedTests {
  @Test func theCounterFollowsItsLeanModel() async {
    await forAll(lists(any(Op.self))).follows(lean("Counter"), fixedCounts)
  }
}
