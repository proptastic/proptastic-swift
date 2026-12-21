import Testing

@testable import Proptastic

/// How a later draw follows an earlier one, as the counterexample says it (decision 193).
@Suite struct RelationTests {
  @Test func eachRelationIsFoundBetweenTwoValuesAsAnEventWritesThem() {
    #expect(Relation.between("7", "7", whole: true) == .same)
    #expect(Relation.between(#""a""#, #""a""#, whole: false) == .same)
    #expect(Relation.between("7", "8", whole: true) == .next)
    #expect(Relation.between("7", "6", whole: true) == .previous)
    #expect(Relation.between("7", "-7", whole: true) == .negated)
    #expect(Relation.between("7", "9", whole: true) == nil)
    // Only whole numbers are one apart.
    #expect(Relation.between("7", "8", whole: false) == nil)
  }

  @Test func aRelationPastWhatANumberHoldsOrSayingNothingNewIsNone() {
    let most = String(Int128.max)
    let least = String(Int128.min)
    #expect(Relation.next.applied(most) == nil)
    #expect(Relation.previous.applied(least) == nil)
    #expect(Relation.negated.applied(least) == nil)
    #expect(Relation.negated.applied("0") == nil)
    #expect(Relation.negated.applied("-3") == "3")
    #expect(Relation.next.applied("1.5") == nil)
    #expect(Relation.same.applied("1.5") == "1.5")
  }

  @Test func aRelationIsSaidByTheEarlierDrawsName() {
    #expect(Relation.same.said("a") == "a")
    #expect(Relation.next.said("a") == "a + 1")
    #expect(Relation.previous.said("a") == "a - 1")
    #expect(Relation.negated.said("a") == "-a")
  }

  @Test func aLaterDrawIsNudgedOnlyWithinItsLastChoicesBound() {
    let choices = [Choice(value: 3, bound: 9), Choice(value: 8, bound: 9)]
    #expect(nudged(choices, by: 1)?.last == Choice(value: 9, bound: 9))
    #expect(nudged(choices, by: 2) == nil)
    #expect(nudged(choices, by: -4)?.map(\.value) == [3, 4])
    #expect(nudged([Choice(value: 1, bound: 9)], by: -2) == nil)
    #expect(nudged([Choice(value: 1, bound: 9)], by: -1)?.last == Choice(value: 0, bound: 9))
    #expect(nudged([Choice(value: .max, bound: .max)], by: 1) == nil)
    #expect(nudged([], by: 0) == nil)
  }

  @Test func onlyNamedDrawsOfOneTypeNeitherKeptAreRelated() {
    let draws = Related(
      values: [Int32(0), Int32(0), Int64(0), Int32(0)], names: ["a", "b", "c", nil],
      kept: [false, false, false, false])
    #expect(draws.relation(0, 1) == .same)
    #expect(draws.relation(0, 2) == nil)
    #expect(draws.relation(0, 3) == nil)
    let kept = Related(values: [Int32(0), Int32(0)], names: ["a", "b"], kept: [true, false])
    #expect(kept.relation(0, 1) == nil)
    let later = Related(values: [Int32(0), Int32(0)], names: ["a", "b"], kept: [false, true])
    #expect(later.relation(0, 1) == nil)
    // A property made without names names none of its draws.
    let none = Related(values: [Int32(0), Int32(0)], names: [], kept: [false, false])
    #expect(none.relation(0, 1) == nil)
  }
}
