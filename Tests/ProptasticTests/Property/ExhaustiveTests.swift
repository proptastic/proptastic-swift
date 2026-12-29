import Foundation
import Testing

@testable import Proptastic

/// What each sequence `domain` draws from draws, in order, if there are at most `most`.
func everyValue<D: Domain>(_ domain: D, most: Int = mostValues) -> [D.Value]? {
  every({ source in _ = source.draw(domain) }, most: most)?.map { choices in
    Source.replay(choices).draw(domain)
  }
}

/// The lines a check of `property` printed as it passed, and the issues it reported, by
/// `body`.
func told<each Value>(
  _ property: Property<repeat each Value>, launch: Launch = [:],
  _ body: @escaping (repeat each Value) throws -> Void
) async -> (lines: [String], issues: [String]) {
  let lines = Seen()
  let issues = Seen()
  let reporting = Reporting(say: issues.add, tell: lines.add)
  await property.check(reporting: reporting, launch: launch, body)
  return (lines.all, issues.all)
}

@Suite struct ExhaustiveTests {
  @Test func everyValueOfASmallDomainOnceSimplestFirst() throws {
    let pairs = domain(booleans(), elements("a", "b", "c")) { flag, letter in "\(flag) \(letter)" }
    #expect(
      everyValue(pairs) == [
        "false a", "false b", "false c", "true a", "true b", "true c",
      ])
  }

  @Test func aBoundedNumberIsEachNumberInItsRange() throws {
    let fifty = try #require(everyValue(integers(UInt8.self).atLeast(1).atMost(50)))
    #expect(fifty.sorted() == Array(1...50))
    #expect(fifty.count == 50)
  }

  @Test func anOptionalIsNilThenEachValue() {
    #expect(everyValue(optionals(booleans())) == [nil, false, true])
  }

  @Test func eachBoundIsFoundAsItsDrawn() throws {
    // How many follows the first draw, so the second choice's bound is the first's value.
    let triangle = integers(UInt64.self).atMost(3).flatMap { count in
      integers(UInt64.self).atMost(count).map { below in [count, below] }
    }
    let pairs = try #require(everyValue(triangle))
    #expect(pairs.count == 10)
    #expect(pairs.prefix(3) == [[0, 0], [1, 0], [1, 1]])
  }

  @Test func theSequencesAreCountedChoiceByChoice() throws {
    let pairs = domain(booleans(), booleans()) { first, second in [first, second] }
    let sequences = try #require(every({ source in _ = source.draw(pairs) }, most: mostValues))
    #expect(sequences.map(\.text) == ["0/1 0/1", "0/1 1/1", "1/1 0/1", "1/1 1/1"])
    #expect(sequence(after: [Choice(value: 1, bound: 1)]) == nil)
  }

  @Test func aDomainWithMoreSequencesThanTheMostIsRefused() {
    let ten = integers(UInt8.self).atLeast(1).atMost(10)
    #expect(everyValue(ten, most: 10) != nil)
    #expect(everyValue(ten, most: 9) == nil)
    #expect(everyValue(lists(booleans()), most: 1_000) == nil)
  }

  @Test func aDomainWithTooManyIsToldByItsFirstDraws() {
    var drew = 0
    func counted(_ most: UInt8) -> Int? {
      drew = 0
      return every(
        { source in
          drew += 1
          _ = source.draw(integers(UInt8.self).atMost(most))
        }, most: 100)?.count
    }
    #expect(counted(100) == nil)
    #expect(drew == 1)
    #expect(counted(99) == 100)
    #expect(drew == 100)
    // A list's flags alone, its lengths: one way more each draw.
    drew = 0
    let growing = every(
      { source in
        drew += 1
        while source.flag(0.5) {}
      }, most: 20)
    #expect(growing == nil)
    #expect(drew == 20)
  }

  @Test func aDomainThatGoesOnGrowingIsRefusedWithoutCountingIt() {
    // Each sequence longer than the last: past the longest, it isn't small.
    #expect(everyValue(lists(booleans()).ofSize(longestValue), most: 2) == nil)
    let longest = lists(integers(UInt8.self).atMost(0)).ofSize(longestValue)
    #expect(everyValue(longest, most: 1)?.count == 1)
  }

  @Test func aRejectedDrawIsStillASequence() {
    // Each value a filter rejects is a sequence before the next it draws: a strict one makes a
    // domain too large.
    let odd = integers(UInt8.self).atMost(3).filter { number in number % 2 == 1 }
    #expect(everyValue(odd, most: 100) == nil)
  }

  @Test func aPassOfEveryValueCountsTheWaysAndWhatItDiscarded() {
    #expect(passedEvery("sides()", ran: 1, discarded: 0) == "sides() passed the 1 way it draws")
    #expect(passedEvery("sides()", ran: 2, discarded: 0) == "sides() passed all 2 ways it draws")
    #expect(
      passedEvery("sides()", ran: 24_000, discarded: 2_000)
        == "sides() passed all 24,000 ways it draws · 2,000 discarded")
  }

  @Test func aRandomPassOverFewValuesSaysHowToCheckThemAll() {
    #expect(
      exhaustibleHint("fees()", tried: 100, ways: 40)
        == "fees() passed 100 tries · this draws 40 ways: .exhaustively() checks them all")
    #expect(
      exhaustibleHint("fees()", tried: 1, ways: 1)
        == "fees() passed 1 try · this draws 1 way: .exhaustively() checks them all")
  }

  @Test func everyValueRunsOnceInPlaceOfTheTriesAndThePassSaysSo() async {
    let seen = Seen()
    let property = forAll(booleans(), Digits()).exhaustively().tries(3)
    let (lines, issues) = await told(property) { flag, digit in
      seen.add("\(flag) \(digit)")
      try assume(digit != 9)
    }
    #expect(issues.isEmpty)
    #expect(seen.all.count == 20)
    #expect(seen.all.prefix(2) == ["false 0", "false 1"])
    #expect(
      lines == [
        "everyValueRunsOnceInPlaceOfTheTriesAndThePassSaysSo() passed all 18 ways it draws · 2 "
          + "discarded"
      ])
  }

  @Test func theFirstValueThatFailsIsTheCounterexample() async throws {
    let property = forAll(Digits()).exhaustively()
    let (lines, issues) = await told(property) { digit in if digit >= 4 { throw Broke() } }
    #expect(lines.isEmpty)
    #expect(
      try #require(issues.only).contains(
        "theFirstValueThatFailsIsTheCounterexample() failed after 5 tries"))
  }

  @Test func drawsWithTooManyValuesAreRefused() async throws {
    let (lines, issues) = await told(forAll(integers(UInt32.self)).exhaustively()) { _ in }
    #expect(lines.isEmpty)
    #expect(
      issues == [
        "proptastic: drawsWithTooManyValuesAreRefused(): .exhaustively() runs every value, but its "
          + "draws have more than 100,000: bound them, or draw them at random"
      ])
  }

  @Test func aRandomPassOverFewValuesHintsThenNoHintOverMany() async {
    let few = await told(forAll(Digits()).seed(0x5eed).tries(10)) { _ in }
    #expect(
      few.lines == [
        "aRandomPassOverFewValuesHintsThenNoHintOverMany() passed 10 tries · this draws 10 "
          + "ways: .exhaustively() checks them all"
      ])
    let many = await told(forAll(Digits()).seed(0x5eed).tries(9)) { _ in }
    #expect(many.lines.isEmpty)
    let one = integers(UInt8.self).atMost(0)
    let drawn = Seen()
    let noted = one.map { number in
      drawn.add("\(number)")
      return number
    }
    let none = await told(forAll(noted).tries(0)) { _ in }
    #expect(none.lines.isEmpty && none.issues.isEmpty)
    // A pass that tried nothing draws nothing to count either.
    #expect(drawn.all.isEmpty)
  }

  /// The hint never names `.exhaustively()` where it would refuse the draws, however many tries ran.
  @Test func theHintIsOnlyForAsManyWaysAsExhaustivelyRuns() async {
    func hinted(_ ways: Int) async -> [String] {
      await told(forAll(integers().atLeast(1).atMost(ways)).tries(100_001)) { _ in }.lines
    }
    #expect(
      await hinted(100_000) == [
        "theHintIsOnlyForAsManyWaysAsExhaustivelyRuns() passed 100,001 tries · this draws 100,000 "
          + "ways: .exhaustively() checks them all"
      ])
    #expect(await hinted(100_001).isEmpty)
  }

  /// A byte or one of its ends is 256 values drawn 258 ways: the hint counts the ways, each a try
  /// `.exhaustively()` runs, so it never says there are more values than there are (decision 196).
  @Test func theHintCountsTheWaysTheDrawsGoNotTheirValues() async {
    let byteOrAnEnd = oneOf(integers(UInt8.self), elements(UInt8(0), 255))
    let passed = await told(forAll(byteOrAnEnd).seed(0x5eed).tries(300)) { _ in }
    #expect(
      passed.lines == [
        "theHintCountsTheWaysTheDrawsGoNotTheirValues() passed 300 tries · this draws 258 ways: "
          + ".exhaustively() checks them all"
      ])
  }

  /// A byte or one of its ends is 256 values drawn 258 ways: a pass of every value counts the ways
  /// it ran, as the hint does, so it never says there are more values than there are (decision
  /// 198).
  @Test func anExhaustivePassCountsTheWaysNotTheValues() async {
    let byteOrAnEnd = oneOf(integers(UInt8.self), elements(UInt8(0), 255))
    let passed = await told(forAll(byteOrAnEnd).exhaustively()) { _ in }
    #expect(
      passed.lines == ["anExhaustivePassCountsTheWaysNotTheValues() passed all 258 ways it draws"])
  }

  /// Steps' runs aren't values a stateful test has `.exhaustively()` for: a pass over few says
  /// nothing, as Java's does.
  @Test func aStatefulPassOverFewRunsGivesNoHint() async {
    let lines = Seen()
    let reporting = Reporting(say: { _ in }, tell: lines.add)
    let one = steps { 0 }.step("tick") { count in count += 1 }
    await forAll(one).seed(0x5eed).check(reporting: reporting)
    #expect(lines.all.isEmpty)
  }

  @Test func theHintIsPaintedWhereColourIsOn() async {
    let painted = await told(
      forAll(Digits()).seed(0x5eed).tries(10), launch: ["PROPTASTIC_COLOR": "always"]
    ) { _ in }
    let name = "theHintIsPaintedWhereColourIsOn()"
    #expect(
      painted.lines == [
        "\u{1b}[1m\(name)\u{1b}[0m \u{1b}[32mpassed\u{1b}[0m 10 tries · \u{1b}[2mthis draws 10 "
          + "ways:\u{1b}[0m \u{1b}[36m.exhaustively()\u{1b}[0m \u{1b}[2mchecks them all\u{1b}[0m"
      ])
  }

  @Test func aLineOfAnotherShapeIsntPaintedAsTheHint() {
    for line in [
      "x passed 1 try · this draws 1 way: .exhaustively() checks them ALL",
      "x passes 1 try · this draws 1 way: .exhaustively() checks them all",
      "x passed 1 try, this draws 1 way: .exhaustively() checks them all",
      "x passed 1 try · it draws 1 value: .exhaustively() checks them all",
      "x passed 1 try · this draws 1 way .exhaustively() checks them all",
      " passed 1 try · this draws 1 way: .exhaustively() checks them all",
      "passed",
    ] {
      #expect(Shapes.exhaustible(line) == nil, "\(line)")
    }
  }

  @Test func thePublicCheckPrintsThePassLine() async {
    let seen = Seen()
    await forAll(booleans(), filePath: outsideAnyPackage).exhaustively().check { flag in
      seen.add("\(flag)")
    }
    #expect(seen.all == ["false", "true"])
  }

  @Test func theCorpusRunsBeforeEveryValue() async throws {
    let package = try Package()
    let kept = Corpus(
      root: package.root.appendingPathComponent(".proptastic/corpus"),
      key: "ProptasticTests.ExhaustiveTests/theCorpusRunsBeforeEveryValue()",
      shape: "ProptasticTests.Digits")
    for text in ["7/9", "8/9"] { try kept.add(try Choices(parsing: text), input: text) }
    let tried = Seen()
    let property = forAll(Digits()).exhaustively()
    await property.check(reporting: Reporting { _ in }, keeping: package.origin) { digit in
      tried.add("\(digit)")
    }
    #expect(tried.all == ["7", "8", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"])
  }
}
