import Testing

@testable import Proptastic

/// What `values` draw, as a domain draws a filter: a flag, then the filter's attempts, each a 0
/// or 1 and a number up to 1,000 in its span, kept where `keep` says, one that draws an odd number
/// drawing a 0 or 1 more where `oddDrawsMore`; then a number after it.
private func drawn(_ values: [UInt64], oddDrawsMore: Bool = false, keep: (UInt64) -> Bool)
  -> Typed
{
  let source = Source.spanned(values.map { value in Choice(value: value, bound: .max) })
  _ = source.choice(1)
  let filter = source.open(.filter)
  for _ in 0..<filterAttempts {
    let attempt = source.open(.attempt)
    _ = source.choice(1)
    let number = source.choice(1_000)
    if oddDrawsMore && number % 2 == 1 { _ = source.choice(1) }
    source.close(attempt)
    if keep(number) { break }
  }
  source.close(filter)
  _ = source.choice(1_000)
  return source.typed
}

/// Whether a number is `kept`.
private func equal(_ kept: UInt64) -> (UInt64) -> Bool { { number in number == kept } }

/// Whether `number` is a ten.
private func tens(_ number: UInt64) -> Bool { number % 10 == 0 }

/// A best of 500 drawn by a filter that keeps tens, its attempt's first choice 1, 7 after it.
private let best = drawn([1, 1, 500, 7], keep: tens)

/// The best with its choice at 2, which the filter's attempt holds, lowered to `value`, and the
/// attempts ahead.
private func ahead(_ value: UInt64) throws -> Ahead {
  let attempt = try #require(best.spans.innermost(2, [.attempt]))
  return Ahead(best, attempt: attempt, at: 2, value)
}

/// The values of `choices`.
private func values(_ choices: [Choice]) -> [UInt64] { choices.map(\.value) }

/// The attempts ahead of a lowered choice a filter drew, and what a run of them says (decision
/// 183).
@Suite struct AheadTests {
  @Test func theAttemptIsDrawnAgainAfterItOneHigherEachTimeUpTo99Times() throws {
    let ahead = try ahead(100)
    let attempts: [UInt64] = (UInt64(100)...199).flatMap { number -> [UInt64] in [1, number] }
    let expected: [UInt64] = [1] + attempts + [7]
    #expect(values(ahead.choices) == expected)
    let bounds: [UInt64] = ahead.choices.map(\.bound)
    let attemptBounds: [UInt64] = (0..<100).flatMap { _ -> [UInt64] in [1, 1_000] }
    let expectedBounds: [UInt64] = [1] + attemptBounds + [1_000]
    #expect(bounds == expectedBounds)
    let places: [Int] = [ahead.at, ahead.from, ahead.end, ahead.copies]
    #expect(places == [2, 1, 3, 99])
    let lowered: UInt64 = ahead.lowered
    #expect(lowered == 100)
  }

  @Test func theAttemptsAheadStopBelowTheBestsValue() throws {
    let ahead = try ahead(495)
    #expect(ahead.copies == 4)
    let expected: [UInt64] = [1, 1, 495, 1, 496, 1, 497, 1, 498, 1, 499, 7]
    #expect(values(ahead.choices) == expected)
  }

  /// Where no value fits below the best's, the candidate is the lowered choice alone.
  @Test func noneAheadWhereNoValueFitsBelowTheBests() throws {
    let ahead = try ahead(499)
    #expect(ahead.copies == 0)
    let expected: [UInt64] = [1, 1, 499, 7]
    #expect(values(ahead.choices) == expected)
    let keptIt = drawn(values(ahead.choices), keep: equal(499))
    #expect(ahead.kept(keptIt) == 0)
    let keptNone = drawn(values(ahead.choices), keep: tens)
    #expect(ahead.kept(keptNone) == nil)
  }

  @Test func theFilterKeepsTheLeastValueAheadItKeeps() throws {
    let ahead = try ahead(101)
    let ran = drawn(values(ahead.choices), keep: tens)
    #expect(ahead.kept(ran) == 9)
    // The number after the filter read the 10th ahead.
    #expect(ahead.readPast(ran, 9))
    #expect(!ahead.readPast(ran, 10))
  }

  @Test func theFilterKeepsTheLoweredValueItself() throws {
    let ahead = try ahead(100)
    let ran = drawn(values(ahead.choices), keep: tens)
    #expect(ahead.kept(ran) == 0)
    #expect(ahead.readPast(ran, 0))
  }

  @Test func aFilterThatKeepsNoneAheadReadsWhatComesAfterThem() throws {
    let ahead = try ahead(495)
    let ran = drawn(values(ahead.choices), keep: equal(0))
    #expect(ahead.kept(ran) == nil)
  }

  @Test func theFilterKeepsOneOfFewAhead() throws {
    let ahead = try ahead(495)
    let ran = drawn(values(ahead.choices), keep: equal(498))
    #expect(ahead.kept(ran) == 3)
  }

  /// An attempt that draws more than the lowered one did puts the attempts after it out of step
  /// with those ahead, so a value the filter kept there isn't one of theirs.
  @Test func aValueKeptOutOfStepWithTheAttemptsAheadIsNoneOfThem() throws {
    let ahead = try ahead(101)
    let ran = drawn(values(ahead.choices), oddDrawsMore: true, keep: equal(1))
    #expect(ahead.kept(ran) == nil)
  }

  /// An attempt with nothing drawn after it is the one kept, and nothing read past it.
  @Test func anAttemptWithNoneAfterItIsTheOneKept() {
    let alone = Source.spanned([Choice(value: 5, bound: .max)])
    let attempt = alone.open(.attempt)
    _ = alone.choice(1_000)
    alone.close(attempt)
    let choices = [Choice(value: 5, bound: 1_000), Choice(value: 6, bound: 1_000)]
    let ahead = Ahead(choices: choices, at: 0, from: 0, end: 1, copies: 1)
    #expect(ahead.kept(alone.typed) == 0)
    #expect(!ahead.readPast(alone.typed, 0))
  }

  /// Only a later attempt of the same filter is one it kept: another span in it isn't.
  @Test func aSpanAfterTheAttemptThatIsNoAttemptIsNotKept() {
    let source = Source.spanned([Choice(value: 5, bound: .max), Choice(value: 6, bound: .max)])
    let filter = source.open(.filter)
    let attempt = source.open(.attempt)
    _ = source.choice(1_000)
    source.close(attempt)
    let other = source.open(.draw)
    _ = source.choice(1_000)
    source.close(other)
    source.close(filter)
    let choices = [Choice(value: 5, bound: 1_000), Choice(value: 6, bound: 1_000)]
    let ahead = Ahead(choices: choices, at: 0, from: 0, end: 1, copies: 1)
    #expect(ahead.kept(source.typed) == 0)
  }

  /// A later attempt of another filter isn't one this filter kept.
  @Test func anotherFiltersAttemptIsNotKept() {
    let source = Source.spanned([Choice(value: 5, bound: .max), Choice(value: 6, bound: .max)])
    for _ in 0..<2 {
      let filter = source.open(.filter)
      _ = source.draw(integers(UInt64.self).atMost(1_000), in: .attempt)
      source.close(filter)
    }
    let choices = [Choice(value: 5, bound: 1_000), Choice(value: 6, bound: 1_000)]
    let ahead = Ahead(choices: choices, at: 0, from: 0, end: 1, copies: 1)
    #expect(ahead.kept(source.typed) == 0)
  }

  @Test func choicesWithNoSpansSayNothingWasKept() throws {
    let ahead = try ahead(495)
    #expect(ahead.kept(Typed(choices: ahead.choices)) == nil)
  }

  /// What a rejected try drew ends where it was first rejected: a draw goes on past a filter that
  /// gave up, but the try ended there.
  @Test func aRejectedTryDrewUpToWhereItWasFirstRejected() {
    let source = Source.spanned([])
    let filter = source.open(.filter)
    _ = source.choice(1)
    source.reject(by: "a filter")
    _ = source.choice(1)
    source.reject(by: "another filter")
    _ = source.choice(1)
    source.close(filter)
    #expect(source.drew.choices.count == 1)
    #expect(source.drew.spans.text == "filter[0,1)")
    #expect(source.typed.choices.count == 3)
    #expect(source.rejected == "a filter")
  }

  @Test func anUnrejectedTryDrewAllItDrew() {
    let source = Source.spanned([])
    _ = source.choice(1)
    #expect(source.drew == source.typed)
  }
}
