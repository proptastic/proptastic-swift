import Foundation
import Testing

@testable import Proptastic

extension Property {
  /// The draws it names as failing whatever their value under `body`, which fails on what the
  /// choices `text` draw, each draw drawn afresh `redraws` times from seed 0x5eed.
  func failingForAny(
    _ text: String, redraws: Int = 20, _ body: @escaping (repeat each Value) throws -> Void
  ) async throws -> [String] {
    let choices = try Choices(parsing: text)
    let run = try seeded(Reporting { _ in })
    let input = draw(.replay(choices))
    guard case .failed(let fault) = await run.attempt(nil, { try body(repeat each input) }) else {
      Issue.record("\(text) passes")
      return []
    }
    let shrunk = Explained(choices: choices, seed: Seed(0x5eed), fault: fault)
    return named(await failsForAny(shrunk, redraws: redraws, run, body))
  }
}

/// Throws `Broke`: a check that fails whatever it's given. A closure of draws whose body is only
/// a `throw` crashes Swift 6.2's type checker.
func broke() throws {
  throw Broke()
}

/// Any 64-bit number, one choice.
struct Anything: Domain {
  typealias Value = UInt64

  func draw(_ source: Source) -> UInt64 { source.choice(.max) }
}

@Suite struct ExplainTests {
  @Test func eachDrawsOwnChoicesAreFoundInOrder() throws {
    let pair = forAll(Digits(), lists(Digits()))
    let choices = try Choices(parsing: "7/9 1/1 3/9 1/1 4/9 0/1")
    let segments: [String] = pair.segments(of: choices).map { segment in segment.text }
    #expect(segments == ["7/9", "1/1 3/9 1/1 4/9 0/1"])
    let digit: Property<UInt64> = forAll(Digits())
    #expect(digit.segments(of: try Choices(parsing: "7/9")) == [try Choices(parsing: "7/9")])
  }
  @Test func aDrawThatPlaysNoPartIsNamed() async throws {
    let free = try await forAll(Digits(), Digits()).failingForAny("5/9 0/9") { cents, _ in
      if cents >= 5 { throw Broke() }
    }
    #expect(free == ["value 2 of 2"])
  }

  @Test func drawsThatEachMatterAreNotNamed() async throws {
    let free = try await forAll(Digits(), Digits()).failingForAny("0/9 0/9") { first, second in
      if first == second { throw Broke() }
    }
    #expect(free.isEmpty)
  }

  @Test func anotherKindOfFailureMeansTheDrawMattered() async throws {
    let free = try await forAll(Digits(), Digits()).failingForAny("0/9 5/9") { _, divisor in
      if divisor < 5 { throw BrokeOtherwise() }
      throw Broke()
    }
    #expect(free == ["value 1 of 2"])
  }

  @Test func aPropertyThatFailsWhateverItsInputNamesEveryDraw() async throws {
    let triple = forAll(Digits(), lists(Digits()), Digits().named("cents"))
    let free = try await triple.failingForAny("0/9 0/1 0/9") { _, _, _ in try broke() }
    #expect(free == ["value 1 of 3", "value 2 of 3", "cents"])
    let one = try await forAll(Digits()).failingForAny("0/9") { _ in try broke() }
    #expect(one == ["the value"])
  }

  @Test func noRedrawsSayNothingAndOneCountedIsHalfOfOne() async throws {
    let pair = forAll(Digits(), Digits())
    let none = try await pair.failingForAny("0/9 0/9", redraws: 0) { _, _ in try broke() }
    #expect(none.isEmpty)
    let one = try await pair.failingForAny("0/9 0/9", redraws: 1) { _, _ in try broke() }
    #expect(one == ["value 1 of 2", "value 2 of 2"])
  }

  @Test func onlyAsManyRedrawsAsAskedAreMade() async throws {
    // The shrunk input's try is the first call, the first draw's simplest value and its one
    // redraw the second and third; a fourth would pass.
    let calls = Calls()
    let free = try await forAll(Digits(), Digits()).failingForAny("0/9 0/9", redraws: 1) { _, _ in
      if calls.next() < 3 { throw Broke() }
    }
    #expect(free == ["value 1 of 2"])
  }

  @Test func theSimplestValueIsATryMore() async throws {
    // With one redraw, a draw that fails at its simplest value and passes at its fresh one
    // mattered: the simplest value's try comes before the fresh ones, not in place of one
    // (decision 197).
    let pair = forAll(Digits(), Digits())
    let free = try await pair.failingForAny("1/9 0/9", redraws: 1) { low, high in
      if low >= 1 && high == 0 { throw Broke() }
    }
    #expect(free.isEmpty)
  }

  @Test func rejectedTriesArentCountedAndFewerThanHalfCountedSayNothing() async throws {
    let pair = forAll(Digits(), Digits())
    // Drawn afresh, the first is 0 about one try in seven: too few are counted to name it.
    let rare = try await pair.failingForAny("0/9 0/9") { first, _ in
      try assume(first == 0)
      throw Broke()
    }
    #expect(rare == ["value 2 of 2"])
    let common = try await pair.failingForAny("0/9 0/9") { first, _ in
      try assume(first < 9)
      throw Broke()
    }
    #expect(common == ["value 1 of 2", "value 2 of 2"])
    // Of one redraw, discarded, none counted is fewer than half of one, rounded up.
    let calls = Calls()
    let discarded = try await pair.failingForAny("0/9 0/9", redraws: 1) { _, _ in
      try assume(calls.next() == 0)
      try broke()
    }
    #expect(discarded.isEmpty)
  }

  @Test func aDrawAFilterRejectsIsntCounted() async throws {
    let pair = forAll(Anything().filter { number in number == 7 }, Digits())
    let free = try await pair.failingForAny("7/18446744073709551615 0/9") { _, _ in try broke() }
    #expect(free == ["value 2 of 2"])
  }

  @Test func eachDrawHasAStreamOfItsOwnKeyedOnTheSeed() {
    var first = redrawStream(Seed(0x5eed), place: 0)
    var second = redrawStream(Seed(0x5eed), place: 1)
    #expect([first.next(), second.next()] == [0x8f6a_70ad_f435_7987, 0x3e25_0e35_b7e4_12c7])
    var other = redrawStream(Seed(0x5eef), place: 0)
    #expect(other.next() != 0x8f6a_70ad_f435_7987)
  }

  @Test func drawsAreNamedByNameElseByPlaceOrAsTheValue() {
    let three = forAll(Digits().named("cents"), Digits(), Digits().named("flags"))
    #expect(three.named([0, 1, 2]) == ["cents", "value 2 of 3", "flags"])
    #expect(
      forAll(Digits(), Digits(), Digits()).named([0, 2]) == ["value 1 of 3", "value 3 of 3"])
    #expect(forAll(Digits()).named([0]) == ["the value"])
    #expect(forAll(Digits().named("cents")).named([0]) == ["cents"])
  }

  @Test func theFactComesAfterTheCounterexampleAndBeforeThePin() async throws {
    let issues = await reported { reporting in
      await forAll(Digits(), Digits()).seed(0x5eed).check(reporting: reporting) { cents, _ in
        if cents >= 5 { throw Broke() }
      }
    }
    #expect(
      try #require(issues.only).hasSuffix(
        """
          shrunk counterexample: 5, 0
                  fails for any: value 2 of 2
                         pin it: .example(5 as UInt64, 0 as UInt64)
          ! value 2 of 2 has no name: name its domain with .named("…")
        """))
  }

  @Test func aRunThatDoesntShrinkOrRedrawsNothingSaysNothing() async throws {
    let unshrunk = await reported { reporting in
      let property = forAll(Digits(), Digits()).seed(0x5eed)
      await property.check(reporting: reporting, launch: ["PROPTASTIC_SHRINK": "false"]) { _, _ in
        try broke()
      }
    }
    #expect(!(try #require(unshrunk.only).contains("fails for any")))
    let off = await reported { reporting in
      let property = forAll(Digits(), Digits()).seed(0x5eed)
      await property.check(reporting: reporting, launch: ["PROPTASTIC_REDRAWS": "0"]) { _, _ in
        try broke()
      }
    }
    #expect(!(try #require(off.only).contains("fails for any")))
  }

}
