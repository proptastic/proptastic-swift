import Testing

@testable import Proptastic

/// What the first `count` tries of a climb from `start` run, `seed` seeding its stream, each
/// scored by `score`.
func climbed(
  _ seed: UInt64, _ count: Int, from start: String, by score: ([Choice]) -> Double
) throws -> [String] {
  var climb = Climb()
  let first = try Choices(parsing: start).choices
  climb.scored(score(first)) { first }
  var random = Splittable(seed: seed)
  return (0..<count).map { _ in
    let drawn = climb.next(&random)
    climb.scored(score(drawn)) { drawn }
    return Choices(drawn).text
  }
}

/// Every choice's value added up.
func total(_ choices: [Choice]) -> Double {
  choices.reduce(0) { sum, choice in sum + Double(choice.value) }
}

/// Minus how far the first number is from `point`; none at all is `none`.
func near(_ point: Double, none: Double) -> ([Choice]) -> Double {
  { choices in choices.first.map { choice in -abs(Double(choice.value) - point) } ?? none }
}

/// The first number, or less than any when there's none.
func firstNumber(_ choices: [Choice]) -> Double {
  choices.first.map { choice in Double(choice.value) } ?? -1
}

/// `texts` without the bound of a choice of every bit.
func unbounded(_ texts: [String]) -> [String] {
  texts.map { text in text.replacingOccurrences(of: "/18446744073709551615", with: "") }
}

// Each list is what the Java edition's Climb ran from the same seed, start and score.
@Suite struct ClimbTests {
  @Test func aChangeThatHelpedGoesTwiceAsFarThenHalf() throws {
    let ran = try climbed(3, 13, from: "40/1000", by: near(700, none: -1_000))
    #expect(
      ran == [
        "", "40/1000", "660/1000", "1000/1000", "661/1000", "662/1000", "664/1000", "668/1000",
        "676/1000", "692/1000", "724/1000", "708/1000", "700/1000",
      ])
  }

  @Test func goodTriesJoin() throws {
    #expect(
      try climbed(5, 8, from: "3/9 4/9", by: total) == [
        "3/9 4/9 3/9 4/9", "3/9 4/9", "3/9 4/9 3/9 4/9", "3/9 4/9 1/9 4/9", "",
        "4/9 4/9 3/9 4/9", "5/9 4/9 3/9 4/9", "7/9 4/9 3/9 4/9",
      ])
  }

  @Test func theWayThatPaysIsTakenMore() throws {
    let longest = try climbed(1, 60, from: "3/9 4/9") { choices in Double(choices.count) }
    #expect(longest[59].split(separator: " ").count > 40)
    // One number: a join is the number again, or two, or nothing.
    let nearest = try climbed(2, 200, from: "40/1000", by: near(700, none: -1_000))
    #expect(nearest[100...].filter(\.isEmpty).count < 25)
  }

  @Test func aBestOfNoChoicesClimbsToNoChoices() throws {
    #expect(try climbed(1, 3, from: "", by: total) == ["", "", ""])
  }

  @Test func aTryWithNoScoreDidntHelp() throws {
    // As a discarded one says none, so no change is made again.
    var climb = Climb()
    climb.scored(1) { [Choice(value: 40, bound: 1_000)] }
    var random = Splittable(seed: 3)
    let ran = (0..<12).map { _ in Choices(climb.next(&random)).text }
    #expect(
      ran == [
        "", "40/1000", "660/1000", "1000/1000", "41/1000", "49/1000", "40/1000",
        "40/1000 40/1000", "1000/1000", "20/1000", "80/1000", "41/1000",
      ])
  }

  @Test func aChoiceOfEveryBitClimbsPastTheLargestSignedOne() throws {
    let ran = try climbed(7, 13, from: "9000000000000000000", by: near(1.2e19, none: -1e30))
    // Past 9223372036854775807, then back by halves.
    #expect(
      unbounded(ran) == [
        "9000000000000000000", "0", "0", "9000000000000000000 9000000000000000000", "0", "",
        "4500000000000000000", "9803848125589857807", "10607696251179715614",
        "12215392502359431228", "15430785004718862456", "13823088753539146842",
        "13019240627949289035",
      ])
  }

  @Test func theBestEightAreKeptAndOfOneScoreTheFirst() {
    var climb = Climb()
    for (score, value) in [(1.0, 1), (1.0, 2), (3.0, 3), (2.0, 4), (3.0, 5)] as [(Double, UInt64)] {
      climb.scored(score) { [Choice(value: value, bound: 99)] }
    }
    #expect(climb.good.map { kept in kept.choices[0].value } == [3, 5, 4, 1, 2])
    for value in UInt64(6)..<20 {
      climb.scored(0) { [Choice(value: value, bound: 99)] }
    }
    #expect(climb.good.map { kept in kept.choices[0].value } == [3, 5, 4, 1, 2, 6, 7, 8])
  }

  @Test func aChangeThatHelpedGoesFurtherDownToo() throws {
    // From 345, down one to 344 helps, so 342, 338, toward 300.
    #expect(
      try climbed(1, 10, from: "900/1000", by: near(300, none: -1e9)) == [
        "346/1000", "402/1000", "", "177/1000", "", "173/1000", "345/1000", "344/1000",
        "342/1000", "338/1000",
      ])
  }

  @Test func aChangeStopsAtTheMostItsChoiceCanBe() throws {
    // From 814, twice as far is past the choice's most, 1,000, so the climb goes another way.
    #expect(
      try climbed(0, 10, from: "600/1000", by: firstNumber) == [
        "606/1000", "0/1000", "619/1000", "632/1000", "658/1000", "710/1000", "814/1000", "",
        "1000/1000", "",
      ])
  }

  @Test func aChangeMayReachTheMostItsChoiceCanBe() throws {
    // The same climb where the most is 1,671: from 839, twice as far lands on it, and it's taken.
    #expect(
      try climbed(0, 11, from: "1/1671", by: firstNumber) == [
        "7/1671", "0/1671", "20/1671", "33/1671", "59/1671", "111/1671", "215/1671", "423/1671",
        "839/1671", "1671/1671", "",
      ])
  }

  @Test func aBigChangeIsNeitherDoubledNorWrapped() throws {
    // A move of more than a quarter of every bit isn't doubled, as twice it wouldn't fit; and
    // once the same move again would wrap past the most a choice can be, it stops.
    let ran = try climbed(5, 6, from: "1/18446744073709551615", by: firstNumber)
    #expect(
      unbounded(ran) == [
        "1", "1", "8350974385709173517", "16701948771418347033", "16701948771418347032",
        "13145571946871622659",
      ])
  }

  @Test func aShorterBestEndsTheChangeThatHelped() throws {
    // A best another label's try made may be shorter than where the last change that helped
    // was: that change isn't made again, and the climb goes on from the new best.
    var climb = Climb()
    climb.scored(1) { [Choice(value: 3, bound: 9), Choice(value: 4, bound: 9)] }
    var random = Splittable(seed: 2)
    let changed = climb.next(&random)
    #expect(Choices(changed).text == "3/9 3/9")
    climb.scored(2) { changed }
    climb.scored(3) { [Choice(value: 5, bound: 9)] }
    #expect(climb.next(&random).isEmpty)
  }

  @Test func aTryBelowTheBestEightIsntKeptOrBuilt() {
    var climb = Climb()
    for value in UInt64(0)..<8 {
      climb.scored(1) { [Choice(value: value, bound: 99)] }
    }
    // Ninth of nine, and tied with the eighth: a later one of a score goes after it.
    let built = Seen()
    climb.scored(1) {
      built.add("tied")
      return []
    }
    climb.scored(0) {
      built.add("lower")
      return []
    }
    #expect(built.all.isEmpty)
    // Higher than all but none: it goes in, and the last of the eight goes.
    climb.scored(2) { [Choice(value: 20, bound: 99)] }
    #expect(climb.good.map { kept in kept.choices[0].value } == [20, 0, 1, 2, 3, 4, 5, 6])
  }

  @Test func aChangeMadeAgainMayReach0() {
    var climb = Climb()
    climb.scored(1) { [Choice(value: 40, bound: 1_000)] }
    climb.moved = Climb.Moved(at: 0, by: -40)
    var random = Splittable(seed: 1)
    #expect(climb.next(&random) == [Choice(value: 0, bound: 1_000)])
    var past = Climb()
    past.scored(1) { [Choice(value: 40, bound: 1_000)] }
    past.moved = Climb.Moved(at: 0, by: -41)
    // Past 0 it goes another way, never round to the top.
    #expect(past.next(&random).allSatisfy { choice in choice.value <= 1_000 })
  }

  @Test func aMoveDoublesWhileItFitsAndTheLeastLongDoublesTo0() {
    let quarter = Int64.max / 2
    #expect(nextMove(quarter - 1, true, true) == 2 * (quarter - 1))
    #expect(nextMove(-(quarter - 1), true, true) == -2 * (quarter - 1))
    #expect(nextMove(quarter, true, true) == quarter)
    #expect(nextMove(-quarter, true, true) == -quarter)
    #expect(nextMove(.min, true, true) == 0)
    #expect(nextMove(6, true, false) == 6)
    #expect(nextMove(-6, false, true) == -3)
    #expect(nextMove(6, false, false) == 0)
  }

  @Test func aDrawOfExactlyHalfAtEvenOddsChanges() throws {
    // A seed whose first draw is exactly 1/2: at the odds a climb starts with, a join's 1/2 of
    // 1, it changes, as a draw under the join's share joins.
    var climb = Climb()
    climb.scored(1) { [Choice(value: 40, bound: 1_000), Choice(value: 3, bound: 9)] }
    var random = Splittable(seed: 0x2fed_f1ef_ce1d_5545)
    var half = Splittable(seed: 0x2fed_f1ef_ce1d_5545)
    #expect(half.nextDouble() == 0.5)
    #expect(Choices(climb.next(&random)).text == "40/1000 9/9")
  }
}
