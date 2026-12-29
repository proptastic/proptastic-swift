import Foundation
import Testing

@testable import Proptastic

private struct Stuck: Error {}

/// How often something happened, told by runs on any thread.
private final class Times: @unchecked Sendable {
  var count = 0
}

/// A dial of 40 places turned by up to 9: 400 ways, all but 100 of them walked.
private func dial(_ turned: @escaping (_ at: Int, _ by: Int) throws -> Int?) -> StatefulProperty<
  Int
> {
  let turns = steps { 0 }.step("turn", integers(Int.self).atLeast(0).atMost(9)) { at, by in
    at = try turned(at, by) ?? (at + by) % 40
  }
  let property = forAll(turns).inEveryState { at in at }
  property.property.places?.walksAfter = 100
  return property
}

/// Two runs of no steps, each way on, and ten on from each of the 361 that reach a state another
/// did first.
private let dialled = 2 + 400 + 361 * 10

/// What checking `property` said failed.
private func failure(_ property: StatefulProperty<Int>, launch: Launch = [:]) async -> String? {
  let issues = Seen()
  await property.check(reporting: Reporting(say: issues.add), launch: launch)
  return issues.all.first
}

/// The event that checking `property`, which passes, wrote.
private func event(_ property: StatefulProperty<Int>) async throws -> [String: Any] {
  let (package, issues) = (try Package(), Seen())
  await property.check(
    reporting: Reporting(say: issues.add, tell: { _ in }), keeping: package.origin, launch: [:])
  #expect(issues.all == [])
  return try package.event()
}

/// Properties whose searches walk on (decision 225).
@Suite struct WalkedPropertiesTests {
  @Test func aRunThatWalksCountsAsOneForEachWay() async throws {
    let turns = Times()
    let found = try await event(
      dial { _, _ in
        turns.count += 1
        return nil
      })
    #expect(found["tries"] as? Int == dialled)
    #expect(turns.count == 17_636)
  }

  @Test func aFarFailureIsShownInTheFewestSteps() async {
    let sticks = dial { at, by in
      if (at, by) == (38, 7) { throw Stuck() }
      return nil
    }
    let failed = await failure(sticks) ?? "it passed"
    #expect(
      failed.contains(
        """
          shrunk steps:
            1. turn(2)
            2. turn(9)
            3. turn(9)
            4. turn(9)
            5. turn(9)
            6. turn(7)    ← 38

        """), "\(failed)")
  }

  @Test func aLabelFirstMarkedByAWalkIsCountedRunByRun() async {
    let property = dial { at, by in
      if at >= 38 { require(50, by < 5, "far") }
      return nil
    }
    #expect(await rare(property) == "  too rare: \"far\" in 185 of 4,012 tries (4.61%), needs 50%")
    property.property.places?.walksAfter = .max
    #expect(await rare(property) == "  too rare: \"far\" in 185 of 4,012 tries (4.61%), needs 50%")
  }

  /// What checking `property` said of the label it held too rarely.
  private func rare(_ property: StatefulProperty<Int>) async -> String? {
    await failure(property)?.split(separator: "\n").dropFirst().first.map(String.init)
  }

  @Test func aLabelTheStateMarksIsCountedForARunThatEndsThereNotOneThatPasses() async {
    let property = dial { at, by in (at, by) == (38, 7) ? 99 : (at + by) % 40 }.inEveryState { at in
      if at == 99 { require(50, true, "off the dial") }
      return at
    }
    for after in [100, .max] {
      property.property.places?.walksAfter = after
      #expect(
        await rare(property)
          == "  too rare: \"off the dial\" in 10 of 4,112 tries (0.243%), needs 50%")
    }
  }

  @Test func aRunIsntWalkedOnOnceOneHasMarkedALabel() async throws {
    let turns = Times()
    let marking = dial { at, by in
      turns.count += 1
      if at == 1 { classify(by >= 5, "far") }
      return nil
    }
    _ = try await event(marking)
    // As many as with each run from the start.
    #expect(turns.count == 18_510)
  }

  @Test func aWalksFailureNoShorterRunMeetsStillFails() async {
    let stuck = Times()
    let sticks = dial { at, by in
      if (at, by) == (38, 7) {
        stuck.count += 1
        if stuck.count == 1 { throw Stuck() }
      }
      return nil
    }
    let failed = await failure(sticks) ?? "it passed"
    #expect(failed.contains("Stuck"), "\(failed)")
    #expect(stuck.count == 4)
  }

  @Test func aSearchStoppedEarlyStillFailsAsAWalkDid() async {
    let stuck = Times()
    let sticks = dial { at, by in
      if (at, by) == (38, 7) {
        stuck.count += 1
        throw Stuck()
      }
      return nil
    }
    // Its budget's spent once a walk fails.
    let stopwatch = Stopwatch { { .seconds(10 * stuck.count) } }
    let failed = await Stopwatch.$current.withValue(stopwatch) {
      await failure(sticks, launch: ["PROPTASTIC_BUDGET": "2s"])
    }
    #expect(failed?.contains("turn(7)") == true, "\(failed ?? "it passed")")
  }
}
