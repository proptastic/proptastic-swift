import Testing

@testable import Proptastic

/// A test nothing fails, so each candidate is run and none is kept.
private var passing: ShrinkTest { ShrinkTest { _ in .passed(nil) } }

/// A recursive value's shape changed and its branches kept (decision 207).
@Suite struct ReshapeTests {
  /// The inmost branch's flag is low, in a branch whose number is 4 of 9.
  @Test func aRaisedFlagIsTriedWithRoomMadeAroundIt() throws {
    let raised = try tree().with(4, 0, 1)
    #expect(try turned(tree(), 4) == [raised, raised.with(3, 0, 5)])
  }

  @Test func aFlagTurnedLowNeedsNoRoom() throws {
    #expect(try turned(tree().with(4, 0, 1), 4) == [tree()])
  }

  @Test func aBranchInNoOtherHasNoRoomToMake() throws {
    #expect(try turned(tree().with(1, 0, 0), 1) == [tree()])
  }

  @Test(arguments: [0, 1, 3]) func itStopsOnceTheBudgetIsSpent(_ budget: Int) async {
    #expect(await reshaped(chain(5), budget: budget, seeing: passing).runs == budget)
  }

  /// 60 branches, each inside the last, have 1,770 ways to put one in another's place.
  @Test func aLargeTreesShapesAreTriedUpTo1500() async {
    #expect(await reshaped(chain(60), budget: 2_000, seeing: passing).runs == 1_500)
  }

  @Test func aRecursiveValueTakesTwiceTheBudget() async {
    let tree = chain(20)
    #expect(await shrunkRelated(tree, budget: 10, seeing: passing).runs == 20)
    #expect(await shrunkRelated(bare(tree.choices), budget: 10, seeing: passing).runs == 10)
  }
}
