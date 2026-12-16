import Foundation
import Testing

@testable import Proptastic

/// The scores `body` said, run as a try whose scores count.
func scoring(_ body: @escaping () async -> Void) async -> [String] {
  let scores = Scores()
  await Scores.$current.withValue(scores) { await body() }
  return scores.all.map { said in "\(said.label)=\(said.score)" }
}

/// Choices of `values`, each under `bound`.
func choices(_ values: [UInt64], under bound: UInt64) -> [Choice] {
  values.map { value in Choice(value: value, bound: bound) }
}

@Suite struct TargetingTests {
  @Test func aTrysScoreForALabelIsTheMostItSaidInTheOrderFirstSaid() async {
    let said = await scoring {
      target(UInt32(3))
      target(7, "items")
      target(-1.5)
      target(Int64(2), "items")
      target(Float(9.5))
    }
    #expect(said == ["=9.5", "items=7.0"])
  }

  @Test func outsideATryAScoreDoesNothingAndATryInsideATryKeepsItsOwn() async {
    target(5)
    let outer = await scoring {
      target(1)
      let inner = await scoring { target(2) }
      #expect(inner == ["=2.0"])
      target(0)
    }
    #expect(outer == ["=1.0"])
    #expect(Scores.current == nil)
  }

  @Test func aScoreIsANumber() {
    let scores = Scores()
    withKnownIssue {
      Scores.$current.withValue(scores) { target(Double.nan) }
    } matching: { issue in
      issue.comments.first?.rawValue == "proptastic: target(…) needs a score, not NaN"
    }
    #expect(scores.all.isEmpty)
  }

  @Test func eachLabelKeepsItsBestTryAndATieKeepsTheFirst() {
    var targeting = Targeting(seed: Seed(0x5eed))
    #expect(!targeting.started)
    let first = choices([1], under: 9)
    let second = choices([2], under: 9)
    targeting.scored([("a", 5)]) { first }
    #expect(targeting.started)
    targeting.scored([("a", 5), ("b", 1)]) { second }
    targeting.scored([("b", 0.5)]) { first }
    #expect(targeting.bests.map { "\($0.label)=\($0.score)" } == ["a=5.0", "b=1.0"])
    targeting.scored([("a", 6)]) { second }
    #expect(targeting.bests.map { "\($0.label)=\($0.score)" } == ["a=6.0", "b=1.0"])
  }

  @Test func theClimbTakesEachLabelInTurnAsJavasDoes() {
    var targeting = Targeting(seed: Seed(0x5eed))
    let first = [
      Choice(value: 5, bound: 9), Choice(value: 0, bound: 9), Choice(value: 1_000, bound: 1_000),
    ]
    targeting.scored([("a", 1)]) { first }
    targeting.scored([("b", 1)]) { [Choice(value: 3, bound: 7), Choice(value: 1, bound: 1)] }
    let next = (0..<6).map { _ in targeting.next().map(\.value) }
    // What the Java edition's Targeting gave from the same seed and the same two bests.
    #expect(
      next == [[5, 5, 0, 1_000], [3, 1], [5, 1, 1_000], [3, 0], [5, 8, 1_000], [3, 1, 1]])
    #expect(targeting.next().map(\.bound) == [9, 9, 1_000], "the bounds are kept")
  }

  @Test func theLabelsAreInOrderOfTheirBytes() {
    var targeting = Targeting(seed: Seed(1))
    targeting.scored([("b", 1), ("a", 2), ("B", 3)]) { [] }
    #expect(targeting.bests.map(\.label) == ["B", "a", "b"])
  }
}

@Suite struct TargetedRunTests {
  /// A failure only a number within 50 of 700,000 reaches, scored by how near it is.
  func nearPoint(scoring: Bool) async -> [String] {
    await reported { reporting in
      let property = forAll(integers(UInt64.self).atMost(1_000_000)).seed(0x5eed).tries(400)
      await property.check(reporting: reporting) { number in
        let away = number > 700_000 ? number - 700_000 : 700_000 - number
        if scoring { target(-Double(away)) }
        if away < 50 { throw Broke() }
      }
    }
  }

  @Test func aTargetClimbsToAFailureTheRandomTriesMiss() async throws {
    #expect(await nearPoint(scoring: false).isEmpty)
    let found = try #require(await nearPoint(scoring: true).only)
    #expect(found.contains("aTargetClimbsToAFailureTheRandomTriesMiss() failed after"))
  }

  @Test func aPassSaysEachLabelsBestInItsEvent() async throws {
    let package = try Package()
    _ = await reported { reporting in
      let property = forAll(Digits()).seed(0x5eed).tries(20)
      await property.check(reporting: reporting, keeping: package.origin) { digit in
        target(digit, "digit")
        target(0.5)
      }
    }
    #expect(package.events.only?.contains(#""targets":{"":0.5,"digit":9.0}"#) == true)
    _ = await reported { reporting in
      await forAll(Digits()).tries(5).check(reporting: reporting, keeping: package.origin) { _ in }
    }
    #expect(package.events.only?.contains("targets") == false)
  }

  /// What a run of 8 tries draws, scoring each by its value where `scoring`.
  func drawn(scoring: Bool) async -> [String] {
    let seen = Seen()
    _ = await reported { reporting in
      let property = forAll(integers(UInt64.self).atMost(1_000_000)).seed(0x5eed).tries(8)
        .allow("nondeterministic", "it counts its tries")
      await property.check(reporting: reporting) { number in
        seen.add("\(number)")
        if scoring { target(number) }
      }
    }
    return seen.all
  }

  @Test func theFirstQuarterOfTheTriesAreRandom() async {
    let random = await drawn(scoring: false)
    let targeted = await drawn(scoring: true)
    #expect(targeted.count == 8)
    #expect(targeted.prefix(2) == random.prefix(2))
    #expect(targeted[2] != random[2])
  }

  @Test func aDecimalIsWrittenAsRustWritesIt() {
    #expect(JSON.decimal(5).text == "5.0")
    #expect(JSON.decimal(1e16).text == "1e16")
    #expect(JSON.decimal(1e-5).text == "1e-5")
    #expect(JSON.decimal(-0.25).text == "-0.25")
    #expect(JSON.decimal(.infinity).text == "null")
  }
}
