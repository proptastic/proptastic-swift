import Foundation
import Testing

@testable import Proptastic

/// The event of a property that failed though no input broke its check (decision 218).
@Suite struct InconclusiveTests {
  /// What `property` said, checked in `package`, and the event it wrote, which says that whole.
  private func ended(
    _ property: Property<UInt64>, in package: Package, _ environment: [String: String] = [:],
    following: (any Floor)? = nil, _ body: @escaping (UInt64) throws -> Void = { _ in }
  ) async throws -> [String: Any] {
    let said = await reported { reporting in
      await property.check(
        reporting: reporting, keeping: package.origin, launch: Launch(environment: environment),
        following: following, body)
    }
    let event = try package.event()
    #expect(event["reason"] as? String == "property-inconclusive")
    #expect(event["rendered"] as? String == said.only)
    #expect(package.saved.isEmpty)
    return event
  }

  @Test func aFailedHealthCheckSaysWhichAndTheDrawsBeforeIt() async throws {
    let package = try Package()
    let event = try await ended(
      forAll(Digits()).seed(0x5eed), in: package, ["PROPTASTIC_COMMANDS": "proptastic"]
    ) { digit in try assume(digit == 9) }
    #expect(event["why"] as? String == "healthCheck")
    #expect(event["names"] as? [String] == ["filter"])
    let made = [event["tries"], event["discarded"]].compactMap { $0 as? Int }
    #expect(made.reduce(0, +) == 99)
    #expect(event["seed"] as? String == "0x5eed")
    #expect(try #require(event["durationMs"] as? Int) < 60_000)
    #expect(event["counterexample"] == nil)
    #expect(event.keys.contains("rerun"))
  }

  @Test func theDrawsOfARunShorterThanTheChecksWindowAreAllCounted() async throws {
    let tries = TryCount()
    let event = try await ended(forAll(Digits()).tries(5), in: try Package()) { _ in
      try assume(tries.next() % 5 == 0)
    }
    #expect(event["why"] as? String == "healthCheck")
    #expect(event["tries"] as? Int == 5)
    #expect(event["discarded"] as? Int == 20)
  }

  @Test func givingUpSaysWhatDiscardedTheMost() async throws {
    let property = forAll(Digits()).tries(3).allow("filter", "this is the run that gives up")
    let event = try await ended(property, in: try Package()) { _ in try assume(false) }
    #expect(event["why"] as? String == "gaveUp")
    #expect(event["names"] as? [String] == ["assume"])
    #expect(event["tries"] as? Int == 0)
    #expect(event["discarded"] as? Int == 31)
  }

  @Test func aLabelTooRareIsNamed() async throws {
    let event = try await ended(forAll(Digits()).seed(0x5eed), in: try Package()) { digit in
      require(10, digit > 9, "over nine")
    }
    #expect(event["why"] as? String == "coverage")
    #expect(event["names"] as? [String] == ["over nine"])
    #expect(try #require(event["tries"] as? Int) >= 100)
  }

  @Test func aLabelUntoldIsNamedWhereItFailsTheProperty() async throws {
    let tries = TryCount()
    let event = try await ended(
      forAll(Digits()).seed(0x5eed), in: try Package(), ["PROPTASTIC_INCOMPLETE": "fail"]
    ) { _ in
      require(10, tries.next() % 11 == 0, "eleventh")
    }
    #expect(event["why"] as? String == "coverage")
    #expect(event["names"] as? [String] == ["eleventh"])
    #expect(event["tries"] as? Int == 6_400)
  }

  @Test func anOutcomeUnmetIsWrittenInPlaceOfThePass() async throws {
    let judging = Judging(unmet: "century", later: false)
    let event = try await ended(
      forAll(Digits()).tries(7), in: try Package(), following: judging)
    #expect(event["why"] as? String == "outcomes")
    #expect(event["names"] as? [String] == ["century"])
    #expect(event["rendered"] as? String == "century never came up")
    #expect(event["tries"] as? Int == 7)
  }

  @Test func aFailureNoTryRepeatsIsFlakyAndNamesNothing() async throws {
    let judging = Judging(unmet: nil, later: true)
    let event = try await ended(
      forAll(Digits()).tries(7), in: try Package(), following: judging)
    #expect(event["why"] as? String == "flaky")
    #expect(event["names"] as? [String] == [])
    #expect(event["tries"] as? Int == 7)
  }

  @Test func aTryThatFailedButNotAgainCountsOnlyThoseThatPassed() async throws {
    let tries = TryCount()
    let judging = Judging(unmet: nil, later: true)
    let event = try await ended(
      forAll(Digits()).tries(7), in: try Package(), following: judging
    ) { _ in
      if tries.next() == 4 { throw Unfound() }
    }
    #expect(event["why"] as? String == "flaky")
    #expect(event["tries"] as? Int == 3)
  }

  @Test func colourIsLeftOutOfTheEvent() async throws {
    let package = try Package()
    let said = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(
        reporting: reporting, keeping: package.origin,
        launch: Launch(environment: ["PROPTASTIC_COLOR": "always"])
      ) { digit in try assume(digit == 9) }
    }
    #expect(try #require(said.only).contains("\u{1b}"))
    #expect(try #require(try package.event()["rendered"] as? String).contains("\u{1b}") == false)
  }
}

/// How many tries ran.
private final class TryCount: @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0

  /// The next try's place, from 1.
  func next() -> Int {
    lock.withLock {
      count += 1
      return count
    }
  }
}

/// A check's own failure.
private struct Unfound: Error {}

/// What a run follows, whose outcome `unmet` never came up, or whose runs it says, `later`, once
/// they all ran, one of which failed.
final class Judging: Floor {
  let unmet: String?
  let later: Bool

  var judgesLater: Bool { later }

  init(unmet: String?, later: Bool) {
    self.unmet = unmet
    self.later = later
  }

  func claim(random: Int, pointed: Pointed, explain: Bool) -> String { "followed" }

  func floor(seed: Seed, rerun: String?) -> Unmet? {
    unmet.map { name in Unmet(name: name, message: "\(name) never came up") }
  }

  var said: [(String, JSON)] { [] }

  func failedLater() throws(ModelFailure) -> Bool { later }
}
