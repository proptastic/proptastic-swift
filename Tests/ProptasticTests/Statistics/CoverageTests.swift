import Foundation
import Testing

@testable import Proptastic

/// How many runs each simulation makes, a seed each: enough to see a rate of 1 in 20.
private let runs = 400

/// The tries a property asks for unless it says.
private let triesAsked = 100

/// How many simulated runs ended each way.
private struct Outcomes {
  var enough = 0
  var tooRare = 0
  var incomplete = 0
}

/// One run of a label held with chance `share`, `asked` for, its stream from `seed`, judged as a
/// run judges: after `triesAsked` tries, then each doubling up to 64 times.
private func simulated(_ share: Double, asked: Double, certainty: Double, seed: Int) -> Verdict {
  var random = SplitMix64(seed: UInt64(seed))
  var judge = Judge(certainty: certainty, exact: false)
  var (held, tried, limit) = (0, 0, triesAsked)
  while true {
    while tried < limit {
      held += Double(random.next() >> 11) / Double(UInt64(1) << 53) < share ? 1 : 0
      tried += 1
    }
    let labels = counted([("label", held)], asking: [("label", asked * 100)])
    let verdict = judge.look(labels, tries: tried)
    let told = !verdict.tooRare.isEmpty || verdict.unsure.isEmpty
    if told || limit == triesAsked * Coverage.more { return verdict }
    limit *= 2
  }
}

/// `runs` runs of a label held with chance `share`, `asked` for, each judged as a run judges.
private func simulate(_ share: Double, asked: Double, certainty: Double) -> Outcomes {
  var outcomes = Outcomes()
  for seed in 0..<runs {
    let verdict = simulated(share, asked: asked, certainty: certainty, seed: seed)
    if !verdict.tooRare.isEmpty {
      outcomes.tooRare += 1
    } else if verdict.unsure.isEmpty {
      outcomes.enough += 1
    } else {
      outcomes.incomplete += 1
    }
  }
  return outcomes
}

@Suite struct CoverageTests {
  @Test func theThresholdIsNineTenthsOfTheShareAsked() {
    #expect(Coverage.tolerance == 0.9)
    #expect(Coverage.more == 64)
    #expect(Coverage.looks == 7)
  }

  @Test func noneHeldInAHundredIsTheChanceNoneWould() {
    // At none held the bound is exact: 0.91^100.
    #expect(abs(Coverage.chance(held: 0, tries: 100, threshold: 0.09) - pow(0.91, 100)) < 1e-15)
    #expect(Coverage.chance(held: 9, tries: 100, threshold: 0.09) == 1)
    #expect(Coverage.chance(held: 100, tries: 100, threshold: 0.09) < 1e-100)
    #expect(Coverage.divergence(0.5, 0.5) == 0)
    #expect(abs(Coverage.divergence(1, 0.5) - log(2)) < 1e-15)
  }

  @Test func aShareFarAboveIsEnoughAtOnce() {
    #expect(Coverage.standing(held: 50, tries: 100, share: 0.10, certainty: 1e-9) == .enough)
    #expect(Coverage.standing(held: 9, tries: 100, share: 0.10, certainty: 0.05) == .unsure)
    // A count on the threshold, 9 of 20 for half, is enough once a call can be made at all.
    #expect(Coverage.standing(held: 9, tries: 20, share: 0.5, certainty: 7) == .enough)
  }

  @Test func noneHeldInAHundredIsTooRareOnlyAtALooserCertainty() {
    #expect(Coverage.standing(held: 0, tries: 100, share: 0.10, certainty: 1e-9) == .unsure)
    #expect(Coverage.standing(held: 0, tries: 100, share: 0.10, certainty: 1e-3) == .tooRare)
    #expect(Coverage.standing(held: 0, tries: 400, share: 0.10, certainty: 1e-9) == .tooRare)
  }

  @Test func aCallIsMadeAtTheLevelAndNotAboveIt() {
    let chance = Coverage.chance(held: 0, tries: 100, threshold: Coverage.tolerance * 0.10)
    let certainty = chance * Coverage.looks
    #expect(certainty / Coverage.looks == chance)
    #expect(Coverage.standing(held: 0, tries: 100, share: 0.10, certainty: certainty) == .tooRare)
    let short = certainty * 0.999_999
    #expect(Coverage.standing(held: 0, tries: 100, share: 0.10, certainty: short) == .unsure)
  }

  @Test func aShareAtTheThresholdIsNeverCalledTooRareAndEndsIncomplete() {
    let outcomes = simulate(0.09, asked: 0.10, certainty: 1e-9)
    #expect(outcomes.tooRare == 0)
    #expect(outcomes.incomplete == runs)
  }

  @Test func wrongCallsStayUnderTheCertaintyAsked() {
    #expect(simulate(0.09, asked: 0.10, certainty: 0.05).tooRare <= runs / 20)
    #expect(simulate(0.089, asked: 0.10, certainty: 0.05).enough <= runs / 20)
  }

  @Test func aClearShortfallAlwaysFailsAndAShareClearlyMetAlwaysPasses() {
    #expect(simulate(0.05, asked: 0.10, certainty: 1e-9).tooRare == runs)
    #expect(simulate(0.20, asked: 0.10, certainty: 1e-9).enough == runs)
  }

  @Test func aLabelCalledEnoughStaysSo() {
    var judge = Judge(certainty: 1e-9, exact: false)
    let half = counted([("half", 50)], asking: [("half", 10)])
    #expect(judge.look(half, tries: 100) == Verdict())
    // Fewer now than would be enough, but it was called.
    let none = counted([("half", 0)], asking: [("half", 10)])
    #expect(judge.look(none, tries: 1_000) == Verdict())
  }

  @Test func noTriesTellNothing() {
    var judge = Judge(certainty: 1e-9, exact: false)
    let any = counted([("any", 0)], asking: [("any", 10)])
    #expect(judge.look(any, tries: 0) == Verdict())
    #expect(judge.look(any, tries: 400).tooRare == ["any"])
  }

  @Test func eachLabelIsJudgedOnItsOwnCount() {
    var judge = Judge(certainty: 1e-9, exact: false)
    let labels = counted(
      [("rare", 0), ("unsure", 36), ("common", 200)],
      asking: [("rare", 10), ("unsure", 10), ("common", 10)])
    let verdict = judge.look(labels, tries: 400)
    #expect(verdict.tooRare == ["rare"])
    #expect(verdict.unsure.map(\.label) == ["unsure"])
    #expect(judge.look(labels, tries: 400).unsure.map(\.label) == ["unsure"])
  }

  @Test func everyValueIsCountedNotSampled() {
    var judge = Judge(certainty: 1e-9, exact: true)
    let labels = counted([("short", 19), ("met", 20)], asking: [("short", 20), ("met", 20)])
    #expect(judge.look(labels, tries: 100) == Verdict(tooRare: ["short"]))
  }

  @Test func anUnsureLabelLeansTheWayItsShareIsAndSaysHowSure() {
    let short = Unsure("short", held: 2, tries: 100, asked: 10)
    #expect(short.leansShort)
    #expect(short.held == 2 && short.tries == 100 && short.asked == 10)
    #expect(abs(short.chance - 7 * Coverage.chance(held: 2, tries: 100, threshold: 0.09)) < 1e-15)
    #expect(short.leans == .tooRare)
    let over = Unsure("over", held: 18, tries: 100, asked: 10)
    #expect(!over.leansShort)
    #expect(over.leans == .enough)
    let near = Unsure("near", held: 9, tries: 100, asked: 10)
    #expect(!near.leansShort)
    #expect(near.chance == 1)
    #expect(near.leans == .neither)
    // At exactly even odds it still leans.
    var even = short
    even.chance = 0.5
    #expect(even.leans == .tooRare)
    even.chance = 0.500_001
    #expect(even.leans == .neither)
  }

  @Test func aLabelsCountIsToldWithItsShareAndWhatWasAsked() {
    #expect(
      Coverage.told("one in eleven", held: 581, tries: 6_400, asked: 10)
        == "\"one in eleven\" in 581 of 6,400 tries (9.08%), needs 10%")
    #expect(
      Coverage.told("rare", held: 1_234, tries: 1_000_000, asked: 2.5)
        == "\"rare\" in 1,234 of 1,000,000 tries (0.123%), needs 2.5%")
    #expect(
      Coverage.told("one", held: 1, tries: 1, asked: 50)
        == "\"one\" in 1 of 1 tries (100%), needs 50%")
  }

  @Test func anIncompleteLabelSaysItsCountAndItsLean() {
    let neither = Unsure("one in eleven", held: 581, tries: 6_400, asked: 10)
    #expect(
      neither.facts(certainty: 1e-9) == [
        Fact(
          key: "incomplete", value: "\"one in eleven\" in 581 of 6,400 tries (9.08%), needs 10%"),
        Fact(key: "leaning", value: "neither way yet; a call needs 1 in 1,000,000,000"),
      ])
    #expect(
      neither.recorded(certainty: 1e-9).text
        == #"{"label":"one in eleven","held":581,"tries":6400,"needs":10.0,"leans":"neither","chance":1.0,"certainty":1e-9}"#
    )
  }

  @Test func aLeanSaysHowOftenItCouldBeWrong() {
    var short = Unsure("short", held: 2, tries: 100, asked: 10)
    short.chance = 1 / 2_150
    #expect(
      short.leaning(certainty: 1e-9)
        == "too rare, wrong at most 1 time in 2,100; a call needs 1 in 1,000,000,000")
    var over = Unsure("over", held: 18, tries: 100, asked: 10)
    over.chance = 0.003
    #expect(
      over.leaning(certainty: 0.001)
        == "enough, wrong at most 1 time in 330; a call needs 1 in 1,000")
    let near = Unsure("near", held: 9, tries: 100, asked: 10)
    #expect(near.leaning(certainty: 0.05) == "neither way yet; a call needs 1 in 20")
  }
}
