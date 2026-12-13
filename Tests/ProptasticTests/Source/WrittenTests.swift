import Testing

@testable import Proptastic

@Suite struct WrittenTests {
  /// Choices written ahead are the next flags and choices, each clamped to its bound, then the
  /// source draws as before.
  @Test func writtenChoicesAreDrawnNextEachClamped() throws {
    let source = Source.replay(try Choices(parsing: "4"))
    source.write([9, 7, 300])
    #expect(source.flag(0))
    #expect(source.choice(9) == 7)
    #expect(source.choice(255) == 255)
    #expect(source.choice(9) == 4)
    #expect(source.choices.text == "1/1 7/9 255/255 4/9")
  }

  /// A lean is the random draw's alone: a replay never leans, and at random it leans with its
  /// chance, to one of as many as it's given.
  @Test func aLeanIsTheRandomDrawsAlone() throws {
    #expect(Source.replay(try Choices(parsing: "1 1")).lean(1, 5) == nil)
    let random = Source.random(3)
    let leans = (0..<4000).compactMap { _ in random.lean(0.25, 3) }
    #expect((900..<1100).contains(leans.count), "\(leans.count)")
    #expect(Set(leans) == [0, 1, 2])
    #expect(random.choices.text.isEmpty)
    #expect(Source.random(3).lean(1, 1) == 0)
    #expect(Source.random(3).lean(0, 1) == nil)
    #expect(Source.random(3).lean(firstUnit(3), 2) == nil)
  }

  /// At random a choice with edges is one of them with its chance, else a choice as any is.
  @Test func aChoiceWithEdgesLeansToThem() throws {
    let random = Source.random(5)
    let drawn = (0..<4000).map { _ in random.choiceOr(1_000_000, likely: [777_777], chance: 0.25) }
    let edges = drawn.filter { value in value == 777_777 }.count
    #expect((900..<1100).contains(edges), "\(edges)")
    #expect(drawn.contains { value in value == 1_000_000 })
    let replay = Source.replay(try Choices(parsing: "12"))
    #expect(replay.choiceOr(10, likely: [3], chance: 1) == 10)
    // A chance of exactly the unit drawn is a miss: below it, never at it.
    let chance = firstUnit(5)
    #expect(Source.random(5).choiceOr(1_000_000, likely: [999_999], chance: chance) != 999_999)
  }

  /// The first unit interval value the random draw from `seed` takes.
  func firstUnit(_ seed: UInt64) -> Double {
    var random = SplitMix64(seed: seed)
    return random.unit()
  }
}
