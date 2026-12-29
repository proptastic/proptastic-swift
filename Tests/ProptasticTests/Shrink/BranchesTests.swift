import Testing

@testable import Proptastic

/// A height, then a branch holding a flag, a key and two branches, the second with one inside
/// it; then a number past them.
func tree() throws -> Branches {
  var recorder = Recorder()
  let draw = recorder.open(.draw, from: 0)
  let top = recorder.open(.branch, from: 1)
  let left = recorder.open(.branch, from: 3)
  recorder.close(left, at: 4)
  let field = recorder.open(.field, from: 4)
  let right = recorder.open(.branch, from: 4)
  let inmost = recorder.open(.branch, from: 5)
  recorder.close(inmost, at: 6)
  recorder.close(right, at: 6)
  recorder.close(field, at: 6)
  recorder.close(top, at: 6)
  recorder.close(draw, at: 7)
  let choices = try Choices(parsing: "2/3 1/1 5/9 3/9 4/9 0/1 8/9").choices
  return try #require(Branches(Typed(choices: choices, spans: recorder.spans(end: 7))))
}

/// `depth` branches, each inside the last, with a number of its own, after a number in none.
func chain(_ depth: Int) -> Typed {
  var recorder = Recorder()
  let spans = (1...depth).map { from in recorder.open(.branch, from: from) }
  for span in spans.reversed() { recorder.close(span, at: depth + 1) }
  let choices = under(9, Array(repeating: 5, count: depth + 1))
  return Typed(choices: choices, spans: recorder.spans(end: depth + 1))
}

/// A try's choices as the tree its branches make, and that tree read back (decision 207).
@Suite struct BranchesTests {
  @Test func eachBranchKeepsWhatItDrewItself() throws {
    let tree = try tree()
    #expect(tree.parts.map { part in part.own.map(\.value) } == [[2, 8], [1, 5], [3], [4], [0]])
    #expect(tree.inside(Branches.top) == [1, 2, 3, 4])
    #expect(tree.inside(3) == [4])
    #expect((0...4).map(tree.outer) == [Branches.top, Branches.top, 1, 1, 3])
    #expect(tree.numbers(1) == [1])
    #expect(tree.numbers(4).isEmpty)
  }

  @Test func choicesWithNoBranchAreNoTree() {
    #expect(Branches(bare(under(9, [1, 2]))) == nil)
  }

  @Test func aBranchTakesAnothersPlace() throws {
    #expect(try tree().replaced(3, by: 4).inside(Branches.top) == [1, 2, 4])
    #expect(try tree().with(1, 1, 6).parts[1].own.map(\.value) == [1, 6])
  }

  @Test func aReplayReadsEachBranchFromItsOwnChoices() throws {
    let replay = BranchReplay(try tree())
    #expect(replay.next(3) == 2)
    replay.opened(10)
    // The number, held to its bound, though the flag comes first; then no flag is left.
    #expect([replay.next(4), replay.next(1), replay.next(9)] == [4, 0, 0])
    replay.opened(11)
    #expect(replay.next(9) == 3)
    replay.closed { span in span == 11 }
    replay.opened(12)
    #expect(replay.next(9) == 4)
    replay.closed { span in span == 12 }
    // A third branch, where the tree had two, and one inside it.
    replay.opened(13)
    replay.opened(14)
    #expect(replay.next(9) == 0)
    replay.closed { span in span >= 10 }
    #expect([replay.next(9), replay.next(9)] == [8, 0])
  }

  /// A limb after one at its bound is held to the next's bound, and any other to none.
  @Test func aWideDrawReadsALimbAtATime() throws {
    let drawn = Source.spanned(try Choices(parsing: "3/3 7/9 5/9").choices)
    let twice = recursive(domain { source in source.wider([3, 9], near: nil, widths: []) }) { $0 }
    let first = drawn.draw(domain { source in (source.choice(3), source.draw(twice)) })
    #expect(first == (3, [0, 0]))
  }

  /// A source reading a tree back gives a wide draw the tree's limbs, and keeps them as choices.
  @Test func aWideDrawFromATreeTakesItsLimbs() throws {
    var recorder = Recorder()
    _ = recorder.open(.branch, from: 2)
    let typed = Typed(choices: under(100, [3, 5]), spans: recorder.spans(end: 2))
    let source = Source.branched(try #require(Branches(typed)))
    #expect(source.wider([3, 9], near: nil, widths: []) == [3, 5])
    #expect(source.choices.text == "3/3 5/9")
  }

  /// Each limb asked for is 100, unless it's held to less.
  @Test func aLimbIsHeldToTheBoundsWhileThoseBeforeItAreTheBounds() throws {
    let limbs = { (first: UInt64, second: UInt64) throws -> [UInt64] in
      var recorder = Recorder()
      _ = recorder.open(.branch, from: 3)
      let choices = under(100, [first, second, 100])
      let tree = Branches(Typed(choices: choices, spans: recorder.spans(end: 3)))
      return BranchReplay(try #require(tree)).limbs([3, 9, 7])
    }
    #expect(try limbs(3, 9) == [3, 9, 7])
    #expect(try limbs(2, 100) == [2, 100, 100])
    #expect(try limbs(3, 8) == [3, 8, 100])
  }
}
