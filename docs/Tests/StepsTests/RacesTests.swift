// "Races in plain code": the counter's lost update and the books' deadlock, found inside code
// that takes ProptasticSync under the PROPTASTIC condition.
import Proptastic
import Races
import Testing

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct RacesTests {
  // snippet: plain-counter-property
  @Test func aLostUpdateIsFound() async {
    let increments = steps { Counter() }
      .step("increment") { counter in counter.increment() }
    await forAll(increments).threads(2).check()
  }
  // end snippet

  // snippet: plain-transfers-property
  @Test func aDeadlockThroughTwoMutexesIsFound() async {
    let moves = steps { Transfers() }
      .step("moveOne", booleans()) { books, fromLondon in
        books.moveOne(fromLondon: fromLondon)
      }
    await forAll(moves).threads(2).check()
  }
  // end snippet
}
