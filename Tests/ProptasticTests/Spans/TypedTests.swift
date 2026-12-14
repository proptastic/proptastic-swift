import Testing

@testable import Proptastic

/// Choices `choices`, with `plain` the same values drawn with no edge.
func edged(_ choices: [Choice], plain: [Choice]) -> Typed {
  Typed(choices: choices, plain: plain)
}

@Suite struct TypedTests {
  @Test func fewerChoicesAreSimplerThenLowerOnes() {
    let (short, long) = (bare(under(9, [9])), bare(under(9, [0, 0])))
    #expect(simpler(short, long) && !simpler(long, short))
    let (low, high) = (bare(under(9, [1, 9])), bare(under(9, [2, 0])))
    #expect(simpler(low, high) && !simpler(high, low))
    #expect(!simpler(low, low))
  }

  @Test func fewerCharactersPastPrintableASCIIAreSimplerHoweverManyChoices() {
    let character = StringOrder.bound
    // "aaaaaa" against "aa😀": more choices, but every character an everyday one.
    let everyday = bare(under(character, [0, 0, 0, 0, 0, 0]))
    let emoji = bare(under(character, [0, 0, 126_464]))
    #expect(simpler(everyday, emoji) && !simpler(emoji, everyday))
    // The last everyday character, `~`, is everyday; the first control isn't.
    let tilde = bare(under(character, [StringOrder.everyday - 1, 0]))
    #expect(simpler(tilde, bare(under(character, [StringOrder.everyday]))))
    #expect(isUnusual(Choice(value: StringOrder.everyday, bound: character)))
    #expect(!isUnusual(Choice(value: StringOrder.everyday - 1, bound: character)))
    // A choice of another bound is no character, however high.
    #expect(!isUnusual(Choice(value: StringOrder.everyday, bound: character - 1)))
    #expect(simpler(bare(under(character - 1, [500])), everyday))
  }

  @Test func betweenTheSameValuesDrawnTwoWaysCharactersCountFirst() {
    let edge = edged(under(StringOrder.bound, [0, 0, 0]), plain: under(9, [1]))
    let other = edged(under(StringOrder.bound, [200]), plain: under(9, [1]))
    #expect(simpler(edge, other) && !simpler(other, edge))
  }

  @Test func anEdgeIsOrderedByItsPlainChoices() {
    let edge = edged(under(9, [7, 0]), plain: under(9, [0, 9]))
    #expect(simpler(bare(under(9, [0, 8])), edge))
    #expect(simpler(bare(under(9, [0, 9])), edge), "no edge is simpler")
    #expect(!simpler(edge, bare(under(9, [0, 9]))))
    let higher = bare(under(9, [1, 0]))
    #expect(simpler(edge, higher))
    #expect(edge.plainChoices == under(9, [0, 9]) && edge.edged)
    #expect(higher.plainChoices == under(9, [1, 0]) && !higher.edged)
  }

  @Test func noEdgeIsSimplerEvenWhenTheEdgesOwnChoicesAreLower() {
    let edge = edged(under(9, [1]), plain: under(9, [5]))
    #expect(simpler(bare(under(9, [5])), edge) && !simpler(edge, bare(under(9, [5]))))
  }

  @Test func betweenTwoEdgesOfOneValueShortlexDecides() {
    let first = edged(under(9, [7, 0]), plain: under(9, [5]))
    let second = edged(under(9, [7, 1]), plain: under(9, [5]))
    #expect(simpler(first, second) && !simpler(second, first))
  }

  @Test func valuesInTurnAreOrderedLowFirstThenShortFirst() {
    #expect(inTurn([1, 2], [1, 3]) == .before)
    #expect(inTurn([1, 3], [1, 2]) == .after)
    #expect(inTurn([1, 2], [1, 2]) == .same)
    #expect(inTurn([1], [1, 0]) == .before)
    #expect(inTurn([1, 0], [1]) == .after)
    #expect(shortlex(under(9, [5]), under(9, [0, 0])) == .before)
    #expect(shortlex(under(9, [0, 0]), under(9, [5])) == .after)
    #expect(shortlex(under(9, [3]), under(8, [3])) == .same)
  }

  @Test func formsReplaceTheChoicesTheyDrewTheOuterOneWinning() {
    let drawn = under(9, [1, 2, 3, 4, 5])
    var forms = Forms()
    #expect(forms.replaced(drawn) == nil)
    forms.said(from: 2, to: 3, under(1, [0, 0]))
    #expect(forms.replaced(drawn) == under(9, [1, 2]) + under(1, [0, 0]) + under(9, [4, 5]))
    forms.said(from: 1, to: 4, under(1, [1]))
    #expect(forms.replaced(drawn) == under(9, [1]) + under(1, [1]) + under(9, [5]))
  }

  @Test func formsApartAreEachKeptAndOneFromTheSamePlaceReplacesTheOther() {
    let drawn = under(9, [1, 2, 3, 4])
    var forms = Forms()
    forms.said(from: 0, to: 1, under(1, [0]))
    forms.said(from: 2, to: 3, under(1, [1]))
    #expect(forms.replaced(drawn) == under(1, [0]) + under(9, [2]) + under(1, [1]) + under(9, [4]))
    forms.said(from: 2, to: 4, under(1, [0, 0]))
    #expect(forms.replaced(drawn) == under(1, [0]) + under(9, [2]) + under(1, [0, 0]))
  }
}
