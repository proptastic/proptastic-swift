import Testing

@testable import Proptastic

/// A state threads could share.
private final class SharedShelf: @unchecked Sendable {
  var count = 0
}

/// Two switches, each set on or off, as the bits of a number.
private func switches() -> Steps<Int> {
  steps { 0 }.step("set", integers(Int.self).atLeast(0).atMost(1), booleans()) { set, at, on in
    set = on ? set | 1 << at : set & ~(1 << at)
  }
}

/// The issues a check of `stateful` reported.
private func issues<S>(_ stateful: StatefulProperty<S>) async -> [String] {
  let seen = Seen()
  await stateful.check(reporting: Reporting(say: seen.add), launch: [:])
  return seen.all
}

/// `.inEveryState { … }.limit(n)`: the most runs it may take (decision 224).
@Suite struct EveryStateLimitTests {
  @Test func aSearchMakesAsManyRunsAsItsGiven() async throws {
    // Two runs of no steps, and four ways on from each of four states.
    let enough = await issues(forAll(switches()).inEveryState { set in set }.limit(18))
    #expect(enough == [])
    #expect(await issues(forAll(switches()).inEveryState { set in set }.limit(.max)) == [])
    let short = await issues(forAll(switches()).limit(17).inEveryState { set in set })
    let failed = try #require(short.first)
    #expect(failed.contains("failed: 17 runs didn't reach every state"))
    #expect(failed.contains("allow more with .limit(…)"))
  }

  @Test func aLimitNeedsEveryStateAndARun() async {
    let alone =
      "proptastic: .limit(…) is how many runs .inEveryState { … } may take to visit every state: "
      + "add that, or say how many random runs to make with .tries(…)"
    #expect(await issues(forAll(switches()).limit(9)) == [alone])
    let none = await issues(forAll(switches()).inEveryState { set in set }.limit(0))
    #expect(none == ["proptastic: .limit(n) takes at least 1 run: 0"])
    let one = await issues(forAll(switches()).inEveryState { set in set }.limit(1))
    #expect(one.first?.contains("didn't reach every state") == true)
    let threads = Seen()
    await forAll(steps { SharedShelf() }.step("add") { shelf in shelf.count += 1 })
      .limit(9).threads(2)
      .check(reporting: Reporting(say: threads.add), launch: [:])
    #expect(threads.all == [alone])
  }

  @Test func theMostRunsItMakesAreThoseThatVisitAndUpToAHundredThousandThatCompare() {
    #expect(StateSearch.limit(17) == 34)
    #expect(StateSearch.limit(100_000) == 200_000)
    #expect(StateSearch.limit(1_000_000) == 1_100_000)
    #expect(StateSearch.limit(.max) == .max / 1_000 + 100_000)
  }
}
