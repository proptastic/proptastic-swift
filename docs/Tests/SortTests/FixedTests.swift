// The quickstart's last step: the fixed sort passes its property, the pinned example kept.
import Proptastic
import SortFixed
import Testing

@Suite struct SortFixedTests {
  @Test func sortsThreeNumbers() {
    #expect(sort([3, 1, 2]) == [1, 2, 3])
  }

  @Test func sortKeepsSize() async {
    let ints = lists(integers(Int.self))
    await forAll(ints)
      .example([0, 0])
      .check { xs in #expect(sort(xs).count == xs.count) }
  }
}
