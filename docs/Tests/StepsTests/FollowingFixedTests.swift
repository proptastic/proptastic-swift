// "Follow a model": the fixed counter passes the same steps, its pin kept.
import CounterFixed
import Proptastic
import Testing

/// The fixed counter and its model.
private struct Fixed {
  var counter = BatchedCounter()
  var i: UInt64 = 0
}

@Suite struct FollowingFixedTests {
  @Test func theCounterFollowsItsModel() async {
    let increment = step("increment")
    let counting = steps { Fixed() }
      .step("increment") { fixed in
        fixed.counter.increment()
        fixed.i += 1
      }
      .step("reset") { fixed in
        fixed.counter.reset()
        fixed.i = 0
      }
      .invariant("get() is the model's i") { fixed in fixed.counter.get() == fixed.i }
    await forAll(counting)
      .example(increment, increment, increment, increment)
      .check()
  }
}
