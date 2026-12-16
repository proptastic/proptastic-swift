// "Follow a model": a batched counter and the one line it should do.
import Counter
import Foundation
import Proptastic
import Testing

// snippet: following-examples
@Test func countsUpToThree() {
  var counter = BatchedCounter()
  counter.increment()
  counter.increment()
  counter.increment()
  #expect(counter.get() == 3)
}
// end snippet

// snippet: following-counting
/// The counter and its model, side by side.
struct Counting: CustomStringConvertible {
  var counter = BatchedCounter()
  var i: UInt64 = 0  // the model: how many increments since the last reset

  var agree: Bool { counter.get() == i }

  var description: String { "get() = \(counter.get()), model i = \(i)" }
}
// end snippet

// snippet: following-steps
func counting() -> Steps<Counting> {
  steps { Counting() }
    .step("increment") { counting in
      counting.counter.increment()
      counting.i += 1
    }
    .step("reset") { counting in
      counting.counter.reset()
      counting.i = 0
    }
    .invariant("get() is the model's i") { counting in counting.agree }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct FollowingTests {
  // snippet: following-check
  @Test func theCounterFollowsItsModel() async {
    await forAll(counting()).check()
  }
  // end snippet

  // snippet: following-pinned
  @Test func theCounterFollowsItsModelPinned() async {
    let increment = step("increment")
    await forAll(counting())
      .example(increment, increment, increment, increment)  // the run it found
      .check()
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
