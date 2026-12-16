// The pattern pages: each property finds its page's bug. They run only where their captures are
// taken (`DocsTests`), so `swift test` here passes.
import Foundation
import Patterns
import Proptastic
import Testing

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct PatternsTests {
  // snippet: round-trip
  @Test func parsingUndoesFormatting() async {
    await forAll(integers().atLeast(0).atMost(1_000_000)).check { cents in
      #expect(Money.parse(Money.format(cents)) == cents)
    }
  }
  // end snippet

  // snippet: time-round-trip
  @Test func aTimeReadsBackAsItWasWritten() async {
    let minutes = times().every(.seconds(60))
    await forAll(minutes).check { time in
      #expect(Stamps.readTime(Stamps.time(time)) == time)
    }
  }
  // end snippet

  // snippet: date-round-trip
  @Test func aDateReadsBackAsItWasWritten() async {
    await forAll(dates()).check { date in
      let text = Stamps.date(date)
      #expect(Stamps.readDate(text) == date)
    }
  }
  // end snippet

  // snippet: order-laws
  @Test func byPriorityIsAnOrder() async {
    await forAll(integers(Int32.self)).checkOrdering(ByPriority())
  }
  // end snippet

  // snippet: equality-laws
  @Test func identifiersAreEqualAsTheyHash() async {
    let text = strings().from(.letters, .digits, "_-")
    await forAll(text.map(Identifier.init)).checkEquals()
  }
  // end snippet

  // snippet: idempotence
  @Test func tidyingTwiceIsTidyingOnce() async {
    await forAll(names()).check { name in
      let once = tidy(name)
      let twice = tidy(once)
      #expect(once == twice)
    }
  }
  // end snippet

  // snippet: invariant
  @Test func aPlaylistNeverHoldsMoreThanFiveSongs() async {
    await forAll(lists(changes()).ofSize(atMost: 20)).check { changes in
      var playlist = Playlist()
      for change in changes {
        change.apply(to: &playlist)
        #expect(playlist.count <= Playlist.limit)
      }
    }
  }
  // end snippet

  // snippet: commutativity
  @Test func combiningBasketsInEitherOrderAgrees() async {
    await forAll(baskets(), baskets()).check { mine, yours in
      let oneWay = combine(mine, yours)
      let otherWay = combine(yours, mine)
      #expect(oneWay == otherWay)
    }
  }
  // end snippet

  // snippet: conservation
  @Test func splittingABillKeepsEveryCent() async {
    let totals = integers().atLeast(0).atMost(100_000)
    let people = integers().atLeast(1).atMost(12)
    await forAll(totals, people).check { totalInCents, people in
      let paid = split(totalInCents, among: people).reduce(0, +)
      #expect(paid == totalInCents)
    }
  }
  // end snippet

  // snippet: reference
  @Test func binarySearchAgreesWithAScan() async {
    await forAll(sortedLists(), digits()).check { sorted, target in
      let expected = sorted.contains(target)
      #expect(contains(sorted, target) == expected)
    }
  }
  // end snippet

  // snippet: metamorphic
  @Test func aHeavierParcelNeverCostsLess() async {
    let weights = integers().atLeast(1).atMost(10_000)
    await forAll(weights, weights).check { weightInGrams, extraGrams in
      let lighter = costInCents(weightInGrams)
      let heavier = costInCents(weightInGrams + extraGrams)
      #expect(heavier >= lighter)
    }
  }
  // end snippet
}

// snippet: names
/// Names as people type them: words, with any number of spaces around them.
func names() -> some Domain<String> {
  lists(elements("Ada", " ", "Lovelace"))
    .ofSize(atMost: 12)
    .map { parts in parts.joined() }
}
// end snippet

// snippet: changes
func changes() -> some Domain<PlaylistChange> {
  oneOf(songs().map(PlaylistChange.add), songs().map(PlaylistChange.remove))
}

func songs() -> some Domain<String> {
  elements("Blackbird", "Yesterday")
}
// end snippet

// snippet: baskets
func baskets() -> some Domain<Basket> {
  maps(elements("apple", "pear"), integers().atLeast(1).atMost(9))
}
// end snippet

// snippet: sorted-lists
func sortedLists() -> some Domain<[Int]> {
  lists(digits()).map { values in values.sorted() }
}

func digits() -> some Domain<Int> {
  integers().atLeast(0).atMost(9)
}
// end snippet

/// Whether the properties that fail on purpose run: only in the child process their capture is
/// taken in.
let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
