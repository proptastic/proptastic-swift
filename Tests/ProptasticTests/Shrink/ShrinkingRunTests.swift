import Foundation
import Testing

@testable import Proptastic

/// An error a check throws, of one type.
struct Broke: Error {}

/// An error a check throws, of another type.
struct BrokeOtherwise: Error {}

/// The running test's run, from seed 0x5eed, reporting through `reporting`, shrinking unless
/// `PROPTASTIC_SHRINK` is `false` in `environment`.
func seeded(_ reporting: Reporting, _ environment: [String: String] = [:]) throws -> Run {
  let asked = Run.Asked(seed: Seed(0x5eed))
  return try #require(
    Run.starting(asked, in: .current, environment: environment, reporting: reporting))
}

/// A failure the third try found: a 7, which threw `Broke`.
let foundSeven = Found(
  choices: under(9, [7]),
  failure: Failure(message: "Broke()", kind: .thrown(type: String(reflecting: Broke.self))),
  shown: "7", tries: 3)

/// How many times a check has run.
final class Calls: @unchecked Sendable {
  private let lock = NSLock()
  private var made = 0
  /// One more call: how many there have been before it.
  func next() -> Int {
    lock.withLock {
      defer { made += 1 }; return made
    }
  }
}

@Suite struct ShrinkingRunTests {
  @Test func aFailureThatPassesWhenItRunsAgainIsFlakyAndNotShrunk() async throws {
    let calls = Calls()
    let reports = await reported { reporting in
      guard let run = try? seeded(reporting) else { return }
      let property = forAll(Digits())
      let found = await property.shrunk(foundSeven, run) { _ in
        if calls.next() < 0 { throw Broke() }
      }
      property.report(run, found)
    }
    #expect(
      try #require(reports.only) == """
        Broke()

        aFailureThatPassesWhenItRunsAgainIsFlakyAndNotShrunk() failed on try 3, then passed \
        when that input ran again (seed 0x5eed)
          counterexample: 7
          ! flaky: the same input passed and failed, so the result depends on more than the input:
            time, shared state, threads or iteration order. A pinned example will be flaky too.
        """)
  }

  @Test func withShrinkingOffTheFailureIsAsFound() async throws {
    let reports = await reported { reporting in
      guard let run = try? seeded(reporting, ["PROPTASTIC_SHRINK": "false"]) else { return }
      let property = forAll(Digits())
      property.report(run, await property.shrunk(foundSeven, run) { _ in throw Broke() })
    }
    #expect(try #require(reports.only).hasSuffix("(seed 0x5eed)\n  counterexample: 7"))
  }

  @Test func aFailureThatComesBackAnotherWayIsKeptAsFound() async throws {
    let calls = Calls()
    var found: Found?
    _ = await reported { reporting in
      guard let run = try? seeded(reporting) else { return }
      found = await forAll(Digits()).shrunk(foundSeven, run) { _ in
        if calls.next() == 0 { throw Broke() }
        throw BrokeOtherwise()
      }
    }
    let kept = try #require(found)
    #expect(kept.choices == foundSeven.choices && !kept.shrunk && !kept.flaky)
  }

  @Test func aSmallerInputThatFailsAnotherWayIsNoStep() async throws {
    var found: Found?
    _ = await reported { reporting in
      guard let run = try? seeded(reporting) else { return }
      found = await forAll(Digits()).shrunk(foundSeven, run) { digit in
        if digit == 0 { throw BrokeOtherwise() }
        if digit >= 5 { throw Broke() }
      }
    }
    let shrunk = try #require(found)
    #expect(shrunk.shown == "5" && shrunk.shrunk)
  }

  @Test(arguments: ["rejected", "refused"])
  func aCandidateWhoseDrawIsRejectedOrRefusedDoesntFail(by: String) async throws {
    let refused = integers(UInt64.self).atLeast(1).atMost(0)
    let domain: Made<UInt64> =
      by == "rejected"
      ? domain { source in
        // Rejected on one choice, as few as a digit kept.
        let digit = source.draw(Digits())
        if digit < 3 { source.reject(by: "a test") }
        return digit
      }
      : domain { source in
        // The refused draw takes one choice, as many as the digit after a kept one.
        let digit = source.draw(Digits())
        return digit < 3 ? source.draw(refused) : digit + 0 * source.draw(Digits())
      }
    var found: Found?
    _ = await reported { reporting in
      guard let run = try? seeded(reporting) else { return }
      var seven = foundSeven
      seven.choices = by == "rejected" ? under(9, [7]) : under(9, [7, 0])
      found = await forAll(domain).shrunk(seven, run) { _ in throw Broke() }
    }
    #expect(try #require(found).shown == "3")
  }

  @Test func aTryThatRecordsTwoIssuesIsPlacedAtTheFirst() async throws {
    let run = try seeded(Reporting { _ in })
    let first = SourceLocation(fileID: "A/A.swift", filePath: "A.swift", line: 1, column: 2)
    let outcome = await run.attempt {
      Issue.record("one", sourceLocation: first)
      Issue.record(
        "two",
        sourceLocation: SourceLocation(fileID: "B/B.swift", filePath: "B.swift", line: 3, column: 4)
      )
    }
    guard case .failed(let failure) = outcome else { Issue.record("passed"); return }
    #expect(failure.kind == .issue(at: "A/A.swift:1:2"))
  }

  @Test func edgesOfValuesThatCantBeToldApartAreDrawnAsBefore() {
    struct Box { let number: Int32 }
    let boxes = integers(Int32.self).atLeast(0).atMost(9).map(Box.init).edges(Box(number: 100))
    let drawn = sampled(boxes, seed: 1, count: 200).map(\.number)
    #expect(drawn.contains(100) && drawn.contains { $0 < 10 })
  }
}
