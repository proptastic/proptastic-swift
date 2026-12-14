import Foundation
import Testing

@testable import Proptastic

/// A byte, one choice up to 255.
struct Byte: Domain {
  typealias Value = UInt64

  func draw(_ source: Source) -> UInt64 { source.choice(255) }
}

/// A byte that has a neighbour of its own: 1,000 more and the hint's remainder by 7.
struct Hinting: Domain {
  typealias Value = UInt64

  func draw(_ source: Source) -> UInt64 {
    let drawn = source.choice(255)
    guard let hint = source.hint else { return drawn }
    source.tookHint()
    return drawn + 1_000 + hint % 7
  }
}

/// A value that sorts before every other, itself too.
struct Eager: Comparable, CustomStringConvertible {
  let value: UInt64
  static func < (_: Eager, _: Eager) -> Bool { true }
  var description: String { "Eager(\(value))" }
}

/// What `a`, `b` and `c` the choices `text` draw over `Byte`s, and the choices drawn, as text.
func lawsReplayed(_ text: String, over domain: some Domain<UInt64> = Byte()) throws -> String {
  let source = Source.replay(try Choices(parsing: text))
  let (first, second, third) = forAll(domain).threeDraws().draw(source)
  return "\(first) \(second) \(third) | \(source.choices.text)"
}

/// A value equal to any other of its kind, hashed as written: equality's laws broken by `hash`.
struct Loose: Hashable, CustomStringConvertible {
  let value: UInt64
  static func == (_: Loose, _: Loose) -> Bool { true }
  func hash(into hasher: inout Hasher) { hasher.combine(value) }
  var description: String { "Loose(\(value))" }
}

/// Numbers in their own order.
struct UInt64Order: SortComparator {
  var order = SortOrder.forward
  func compare(_ lhs: UInt64, _ rhs: UInt64) -> ComparisonResult {
    lhs < rhs ? .orderedAscending : lhs > rhs ? .orderedDescending : .orderedSame
  }
}

/// Numbers by their tens, inconsistent with `==`.
struct ByTens: SortComparator {
  var order = SortOrder.forward
  func compare(_ lhs: UInt64, _ rhs: UInt64) -> ComparisonResult {
    UInt64Order().compare(lhs / 10, rhs / 10)
  }
}

/// Numbers by `<=`, which puts a number before itself.
struct Sloppy: SortComparator {
  var order = SortOrder.forward
  func compare(_ lhs: UInt64, _ rhs: UInt64) -> ComparisonResult {
    lhs <= rhs ? .orderedAscending : .orderedDescending
  }
}

@Suite struct LawsTests {
  /// Decision 171: `b` is drawn again from `a`'s own choices after a set flag, and `c` from
  /// `b`'s, a set flag taking no choices of the value's own; two clear flags draw the value
  /// alone.
  @Test func aFlagDrawsTheNextValueAgainFromTheOneBefore() throws {
    #expect(try lawsReplayed("7 1 0 0 9") == "7 7 9 | 7/255 1/1 0/1 0/1 9/255")
    #expect(try lawsReplayed("7 1 1") == "7 7 7 | 7/255 1/1 1/1")
    #expect(try lawsReplayed("7 0 0 8 1") == "7 8 8 | 7/255 0/1 0/1 8/255 1/1")
    #expect(try lawsReplayed("7 0 0 8 0 0 9") == "7 8 9 | 7/255 0/1 0/1 8/255 0/1 0/1 9/255")
    #expect(forAll(Byte()).threeDraws().names == ["a", "b", "c"])
  }

  /// The hint whose bit 61 is set, or the one no leaf takes, moves one choice: the place, the
  /// way and the power, each a choice; up to the bound where it passes it, down to 0 where it
  /// passes 0.
  @Test func aNearDrawMovesOneChoiceByAPowerOfTwo() throws {
    // A hint of 0 no byte takes: choice 0 up by 2^3; `c` a copy of `b`.
    #expect(
      try lawsReplayed("7 0 1 0 0 1 3 1")
        == "7 15 15 | 7/255 0/1 1/1 0/9223372036854775807 0/0 1/1 3/7 1/1")
    let nudge = UInt64(1) << 61
    #expect(try lawsReplayed("250 0 1 \(nudge) 0 1 3 1").hasPrefix("250 255 255 |"))
    #expect(try lawsReplayed("7 0 1 \(nudge) 0 0 7 1").hasPrefix("7 0 0 |"))
    #expect(try lawsReplayed("7 0 1 \(nudge) 0 0 1 1").hasPrefix("7 5 5 |"))
    // A value that took no choices has none to move.
    let source = Source.random(1)
    #expect(moved(source, []).isEmpty)
    #expect(source.mark == 0)
  }

  /// A near draw's hint goes to the first leaf drawn with a neighbour, and a copy of a value
  /// drawn near replays its hints, so equals it; a hint whose bit 61 is set moves a choice, though
  /// a leaf would take it.
  @Test func aHintGoesToALeafWithANeighbour() throws {
    let hinting = Hinting()
    #expect(try lawsReplayed("7 0 1 3 1", over: hinting).hasPrefix("7 1010 1010 |"))
    let nudge = UInt64(1) << 61
    #expect(try lawsReplayed("7 0 1 \(nudge) 0 1 3 1", over: hinting).hasPrefix("7 15 15 |"))
    let source = Source.replay([], hints: [4])
    #expect(source.hint == 4 && !source.tookEveryHint)
    source.tookHint()
    #expect(source.hint == nil && source.tookEveryHint)
  }

  @Test func aMoveIsHeldToItsBoundAndToTheTopOfEveryBit() {
    let wide = [Choice(value: .max - 1, bound: .max)]
    let up = Source.replay(
      [Choice(value: 0, bound: 0), Choice(value: 1, bound: 1)] + [Choice(value: 62, bound: 62)])
    #expect(moved(up, wide) == [Choice(value: .max, bound: .max)])
    let none = Source.replay([Choice(value: 0, bound: 0), Choice(value: 1, bound: 1)])
    #expect(moved(none, [Choice(value: 0, bound: 0)]) == [Choice(value: 0, bound: 0)])
  }

  /// At random, about one try in 4 draws `b` from `a`'s own choices, so equal, and one in 4 near
  /// them: over bytes, which have no neighbour of their own, one choice moved.
  @Test func atRandomEqualAndNearValuesAreCommon() {
    let three = forAll(Byte()).threeDraws()
    var equal = 0
    var near = 0
    for seed in UInt64(0)..<2_000 {
      let (first, second, _) = three.draw(.random(seed))
      equal += first == second ? 1 : 0
      near += first != second && (first ^ second).nonzeroBitCount == 1 ? 1 : 0
    }
    #expect((400..<650).contains(equal))
    #expect((300..<650).contains(near))
  }

  @Test func eachEqualityLawIsNamedWhereItBreaks() {
    let laws = EqualityLaws<Int>(
      equals: { one, other in one == other || (one == 1 && other == 2) }, hashed: { value in value }
    )
    #expect(laws.broken([1, 1, 1]) == nil)
    #expect(laws.broken([1, 2, 3]) == "symmetric: a == b is true, but b == a is false")
    let never = EqualityLaws<Int>(equals: { _, _ in false }, hashed: { value in value })
    #expect(never.broken([0, 0, 0]) == "reflexive: a == a is false")
    let middle = EqualityLaws<Int>(
      equals: { one, other in one == other || abs(one - other) == 1 }, hashed: { _ in 0 })
    #expect(middle.broken([1, 2, 3]) == "transitive: a == b and b == c, but a == c is false")
    let hashing = EqualityLaws<Int>(equals: { _, _ in true }, hashed: { value in value })
    #expect(hashing.broken([4, 4, 5]) == "hash: b == c, but b hashes to 4 and c to 5")
  }

  @Test func eachOrderLawIsNamedWhereItBreaks() {
    let always = OrderLaws<Int>(compare: { _, _ in .orderedAscending }, equals: ==)
    #expect(
      always.broken([1, 2, 3]) == "reflexive: compare(a, a) is .orderedAscending, not .orderedSame")
    let later = OrderLaws<Int>(
      compare: { one, _ in one < 3 ? .orderedSame : .orderedDescending }, equals: ==)
    #expect(
      later.broken([1, 2, 3]) == "reflexive: compare(c, c) is .orderedDescending, not .orderedSame")
    let first = OrderLaws<Int>(
      compare: { one, other in one == other ? .orderedSame : .orderedAscending }, equals: ==)
    #expect(
      first.broken([1, 2, 3])
        == "antisymmetric: compare(a, b) is .orderedAscending and compare(b, a) is .orderedAscending"
    )
    let total = OrderLaws<Int>(
      compare: { one, other in UInt64Order().compare(UInt64(one), UInt64(other)) }, equals: ==)
    #expect(total.broken([1, 2, 3]) == nil)
    #expect(total.broken([3, 1, 1]) == nil)
    #expect(reversed(.orderedSame) == .orderedSame)
  }

  @Test func transitivitySaysWhichComparisonsBrokeIt() {
    // Rock, paper, scissors: each beats the next.
    let cycle = OrderLaws<Int>(
      compare: { one, other in
        one == other
          ? .orderedSame : (one + 1) % 3 == other ? .orderedAscending : .orderedDescending
      },
      equals: ==)
    #expect(
      cycle.broken([0, 1, 2])
        == "transitive: compare(a, b) is .orderedAscending and compare(b, c) is .orderedAscending, "
        + "but compare(a, c) is .orderedDescending")
    #expect(
      cycle.broken([0, 2, 1])?.hasPrefix("transitive: compare(a, b) is .orderedDescending") == true)
  }

  @Test func aLevelPairOrderedApartFromAThirdBreaksTransitivity() {
    // Level within 1: 1 and 2 level, 2 and 3 level, but 1 before 3.
    let near = OrderLaws<Int>(
      compare: { one, other in
        abs(one - other) <= 1 ? .orderedSame : one < other ? .orderedAscending : .orderedDescending
      },
      equals: ==)
    #expect(
      near.broken([2, 1, 3])
        == "transitive: compare(a, b) is .orderedSame, but compare(a, c) is .orderedSame and "
        + "compare(b, c) is .orderedAscending")
    #expect(near.broken([1, 1, 5]) == nil)
    #expect(
      near.broken([1, 2, 3])
        == "transitive: compare(a, b) is .orderedSame, but compare(a, c) is .orderedAscending and "
        + "compare(b, c) is .orderedSame")
  }

  @Test func consistentWithEqualsOnlyWarns() {
    let byTens = OrderLaws<Int>(
      compare: { one, other in ByTens().compare(UInt64(one), UInt64(other)) }, equals: ==)
    let shown = { (value: Int) in "\(value)" }
    #expect(byTens.broken([1, 2, 1]) == nil)
    #expect(
      byTens.warned([1, 2, 1], shown: shown)
        == "! consistent with equals: compare(a, b) is .orderedSame, but a == b is false, with "
        + "a = 1 and b = 2: a collection kept sorted and unique by it keeps only one of them")
    #expect(byTens.warned([1, 1, 1], shown: shown) == nil)
    let apart = OrderLaws<Int>(
      compare: { one, other in UInt64Order().compare(UInt64(one), UInt64(other)) },
      equals: { _, _ in true })
    #expect(
      apart.warned([2, 1, 1], shown: shown)
        == "! consistent with equals: compare(a, b) isn't .orderedSame, but a == b is true, with "
        + "a = 2 and b = 1: a collection kept sorted and unique by it keeps both as different")
  }

  @Test func checkEqualsFindsAHashThatDisagreesWithEquals() async throws {
    let issues = await reported { reporting in
      await forAll(Byte().map(Loose.init)).seed(0x5eed).checkEquals(reporting: reporting)
    }
    let report = try #require(issues.only)
    #expect(report.hasPrefix("hash: b == c, but b hashes to "))
    #expect(report.contains("a = Loose(0), b = Loose(0), c = Loose(1)"))
  }

  @Test func aTotalOrderAndAnEqualityKeepEveryLaw() async {
    let issues = await reported { reporting in
      await forAll(Byte()).seed(0x5eed).checkEquals(reporting: reporting)
      await forAll(Byte()).seed(0x5eed).checkOrdering(UInt64Order(), reporting: reporting)
      await forAll(Byte()).seed(0x5eed).checkOrdering(reporting: reporting)
    }
    #expect(issues.isEmpty)
  }

  @Test func anOrderThatBreaksALawFailsAndOneInconsistentWithEqualsWarns() async throws {
    let warnings = Seen()
    let issues = Seen()
    let reporting = Reporting(say: issues.add, warn: warnings.add)
    await forAll(Byte()).seed(0x5eed).checkOrdering(ByTens(), reporting: reporting)
    #expect(issues.all.isEmpty)
    #expect(try #require(warnings.all.only).hasPrefix("! consistent with equals: "))
    await forAll(Byte()).seed(0x5eed).checkOrdering(Sloppy(), reporting: reporting)
    #expect(
      try #require(issues.all.only).hasPrefix("reflexive: compare(a, a) is .orderedAscending"))
  }

  @Test func aThreeValueExampleIsForTheLawsAndTheLawsTakeNoOther() async {
    let issues = await reported { reporting in
      await forAll(Byte()).example(1, 2, 3).check(reporting: reporting) { _ in }
      await forAll(Byte()).example(1).checkEquals(reporting: reporting)
      await forAll(Byte()).example(1).checkOrdering(UInt64Order(), reporting: reporting)
    }
    #expect(
      issues == [
        "an example of three values, .example(a, b, c), is for checkEquals() and checkOrdering(…): "
          + ".check(…) draws one, pinned as .example(a)",
        "checkEquals() draws three values, a, b and c: pin them as .example(a, b, c)",
        "checkOrdering(…) draws three values, a, b and c: pin them as .example(a, b, c)",
      ])
  }

  @Test func aThreeValueExampleRunsFirst() async throws {
    let issues = await reported { reporting in
      await forAll(Byte()).example(3, 2, 1).checkOrdering(Sloppy(), reporting: reporting)
    }
    let report = try #require(issues.only)
    #expect(report.hasPrefix("reflexive: compare(a, a) is .orderedAscending"))
    #expect(report.contains("failed on example 1 of 1"))
    #expect(report.contains("counterexample: a = 3, b = 2, c = 1"))
  }

  @Test func aBrokenOwnOrderFails() async throws {
    let issues = await reported { reporting in
      await forAll(Byte().map(Eager.init)).seed(0x5eed).checkOrdering(reporting: reporting)
    }
    #expect(try #require(issues.only).hasPrefix("reflexive: compare(a, a) is .orderedAscending"))
  }

  /// What breaks in `check`, a public check, is recorded at the line of its `forAll(…)`,
  /// `line`, its message starting `law`.
  func recorded(_ law: String, line: Int, _ check: () async -> Void) async {
    let here = SourceLocation(fileID: #fileID, filePath: outsideAnyPackage, line: line, column: 1)
    await withKnownIssue {
      await check()
    } matching: { issue in
      issue.sourceLocation == here && issue.comments.first?.rawValue.hasPrefix(law) == true
    }
  }

  @Test func thePublicChecksRecordWhatBreaksAtTheirForAll() async {
    let loose = forAll(Byte().map(Loose.init), filePath: outsideAnyPackage)
    await recorded("hash: ", line: #line - 1) { await loose.checkEquals() }
    let bytes = forAll(Byte(), filePath: outsideAnyPackage)
    await recorded("reflexive: ", line: #line - 1) { await bytes.checkOrdering(Sloppy()) }
    let eager = forAll(Byte().map(Eager.init), filePath: outsideAnyPackage)
    await recorded("reflexive: ", line: #line - 1) { await eager.checkOrdering() }
  }

  @Test func theValuesOwnOrderAndThePublicChecksRun() async {
    await forAll(Byte(), filePath: outsideAnyPackage).tries(20).checkOrdering()
    await forAll(Byte(), filePath: outsideAnyPackage).tries(20).checkEquals()
    // By tens, inconsistent with `==`: it warns on stderr, and passes.
    await forAll(Byte(), filePath: outsideAnyPackage).tries(20).checkOrdering(ByTens())
    #expect(Property<UInt64, UInt64>.compared((1, 2), (1, 3)) == .orderedAscending)
    #expect(Property<UInt64, UInt64>.compared((1, 3), (1, 2)) == .orderedDescending)
    #expect(Property<UInt64, UInt64>.compared((2, 1), (1, 3)) == .orderedDescending)
    #expect(Property<UInt64, UInt64>.compared((1, 2), (1, 2)) == .orderedSame)
    #expect(Property<UInt64, UInt64>.equal((1, 2), (1, 2)))
    #expect(!Property<UInt64, UInt64>.equal((1, 2), (1, 3)))
  }
}
