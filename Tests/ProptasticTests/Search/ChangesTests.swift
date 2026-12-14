import Testing

@testable import Proptastic

/// An input of `text`'s choices, with no encodings.
func input(_ text: String) throws -> Search.Input {
  Search.Input(try choices(text).choices)
}

/// The values of an input.
func values(_ input: Search.Input) -> [UInt64] {
  input.choices.map(\.value)
}

@Suite struct ChangesTests {
  typealias Changes = Search.Changes

  let from = "1/9 2/9 3/9 4/9 5/9 6/9 7/9 8/9 9/9 0/9 1/9 2/9"
  let other = "11/99 12/99 13/99 14/99 15/99 16/99 17/99 18/99 19/99 20/99"

  /// What `change` makes of `from` with `other`, from 400 seeds.
  func made(
    _ change: (Search.Input, Search.Input, inout Splittable) -> Search.Input,
    _ from: String? = nil, _ other: String? = nil
  ) throws -> [Search.Input] {
    let (from, other) = (try input(from ?? self.from), try input(other ?? self.other))
    return (0..<400).map { seed in
      var random = Splittable(seed: UInt64(seed))
      return change(from, other, &random)
    }
  }

  @Test func aMutatedInputKeepsEachChoiceWithinItsBound() throws {
    var random = Splittable(seed: 5)
    let from = try input("1/1 7/9 0/1 200/255")
    let other = try input("1/1 3/9 1/1 2/255 0/1")
    var lengths: Set<Int> = []
    for _ in 0..<1_000 {
      let mutated = Changes.mutated(from, among: [other], &random)
      lengths.insert(mutated.count)
      #expect(mutated.choices.allSatisfy { $0.value <= $0.bound })
    }
    #expect(lengths.count > 4)
    #expect(!Changes.mutated(Search.Input(), among: [other], &random).isEmpty)
    // With no others, a splice or a copy takes from the input itself.
    #expect(Changes.mutated(from, among: [], &random).count <= 2 * 4 * 4 + 4)
  }

  @Test func aDeletedSpanIsUpTo8ChoicesInARow() throws {
    var spans: Set<Int> = []
    for made in try made({ from, _, random in Changes.deleted(from, &random) }) {
      let (all, left) = (values(try input(from)), values(made))
      let gone = all.count - left.count
      spans.insert(gone)
      let start = all.indices.first { $0 >= left.count || all[$0] != left[$0] } ?? left.count
      #expect(Array(all[..<start]) == Array(left[..<start]))
      #expect(Array(all[(start + gone)...]) == Array(left[start...]))
    }
    #expect(spans == Set(1...8))
    #expect(
      try made({ from, _, random in Changes.deleted(from, &random) }, "4/9").allSatisfy {
        $0.isEmpty
      })
  }

  @Test func aDuplicatedSpanFollowsItself() throws {
    var spans: Set<Int> = []
    for made in try made({ from, _, random in Changes.duplicated(from, &random) }) {
      let (all, longer) = (values(try input(from)), values(made))
      let span = longer.count - all.count
      spans.insert(span)
      let start = all.indices.first { all[$0] != longer[$0] } ?? all.count
      // The span ends where the copy starts, so the copy repeats what's just before it.
      let repeats = { (begin: Int) -> Bool in
        let first = Array(longer[begin..<(begin + span)])
        return first == Array(longer[(begin + span)..<(begin + 2 * span)])
      }
      let candidates = Array((0...min(start, all.count - span)).reversed())
      let begin = try #require(candidates.first(where: repeats))
      #expect(Array(all[..<(begin + span)]) == Array(longer[..<(begin + span)]))
      #expect(Array(all[(begin + span)...]) == Array(longer[(begin + 2 * span)...]))
    }
    #expect(spans == Set(1...8))
  }

  @Test func aSpliceIsThisInputToACutThenTheOtherFromThere() throws {
    var cuts: Set<Int> = []
    for made in try made(Changes.spliced) {
      let (mine, theirs, spliced) = (
        values(try input(from)), values(try input(other)), values(made)
      )
      let cut = spliced.prefix { $0 < 10 }.count
      cuts.insert(cut)
      #expect(Array(spliced[..<cut]) == Array(mine[..<cut]))
      #expect(Array(spliced[cut...]) == Array(theirs[min(cut, theirs.count)...]))
    }
    #expect(cuts.min() == 0 && cuts.max() == 12)
  }

  @Test func aCopiedSpanIsTheOthersAtTheSamePlace() throws {
    var spans: Set<Int> = []
    for made in try made(Changes.copied) {
      let (mine, copied) = (values(try input(from)), values(made))
      #expect(copied.count == mine.count)
      let theirs = copied.indices.filter { copied[$0] >= 10 }
      if let first = theirs.first, let last = theirs.last {
        #expect(theirs.count == last - first + 1)
        spans.insert(theirs.count)
        #expect(theirs.allSatisfy { copied[$0] == 11 + UInt64($0) })
      }
      #expect(copied.indices.filter { !theirs.contains($0) }.allSatisfy { copied[$0] == mine[$0] })
    }
    #expect(spans == Set(1...8))
    // Nothing to copy, or nothing at the place copied from, leaves it as it was.
    #expect(try made(Changes.copied, "1/9", "").allSatisfy { $0.written.text == "1/9" })
    let short = try made(Changes.copied, "1/9", "11/99 12/99 13/99").map(\.written.text)
    #expect(Set(short) == ["1/9", "11/99"])
  }

  @Test func aChangedChoiceIsOneChoiceChangedWithinItsBound() throws {
    var changed: Set<Int> = []
    for made in try made({ from, _, random in Changes.changedOne(from, &random) }) {
      let (mine, theirs) = (values(try input(from)), values(made))
      let differ = mine.indices.filter { mine[$0] != theirs[$0] }
      #expect(differ.count <= 1)
      changed.formUnion(differ)
    }
    #expect(changed == Set(0..<12))
  }

  @Test func anEmptyInputBecomesTheOther() throws {
    var random = Splittable(seed: 1)
    #expect(Changes.once(Search.Input(), try input(other), &random).written.text == other)
  }

  @Test func eachChoiceKeepsItsEncodingThroughAChange() throws {
    let source = Source.replay(try choices("1/1 0/1"))
    _ = source.flag(0.5)
    _ = source.draw(integers(UInt8.self))
    _ = source.flag(0.5)
    let from = Search.Input(drawn: source)
    let whole = try #require(from.encodings[1])
    #expect(from.encodings[0] == nil && from.encodings[2] == nil)
    let doubled = Search.Input.joined([from.slice(0, 2), from.slice(1, 3)])
    #expect(doubled.encodings == [nil, whole, whole, nil])
    #expect(doubled.choices[2] == Choice(value: 0, bound: 255))
  }

  @Test func anIntegerDrawnInTwoChoicesHasNoEncoding() {
    let source = Source.random(3)
    _ = source.draw(integers(UInt128.self))
    #expect(source.encodings.isEmpty)
    _ = source.draw(integers(UInt64.self))
    #expect(Array(source.encodings.keys) == [2])
  }
}
