import Foundation
import Testing

@testable import Proptastic

/// A digit, one choice up to 9.
struct Digits: Domain {
  // Said, not inferred from `draw`: inferring it, Swift 6.2 loses it in some files.
  typealias Value = UInt64

  func draw(_ source: Source) -> UInt64 { source.choice(9) }
}

/// A file in no package, for a test that must call the public `check`: what the property keeps
/// goes to the temporary folder's `proptastic`, never into this package, so mutants can run at
/// once. A test that needn't calls `check(reporting:)`, which keeps nothing.
let outsideAnyPackage = "/proptastic-tests/outside-any-package/Tests.swift"

/// What a check saw, kept across its tries.
final class Seen: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []
  func add(_ value: String) { lock.withLock { kept.append(value) } }
  var all: [String] { lock.withLock { kept } }
}

/// What `body` reports through the `Reporting` it's given, kept rather than recorded as issues.
func reported(_ body: (Reporting) async -> Void) async -> [String] {
  let reports = Seen()
  await body(Reporting { text in reports.add(text) })
  return reports.all
}

@Suite struct PropertyTests {
  @Test func aPassingPropertyMakesItsTriesAndRecordsNothing() async {
    let tries = Seen()
    let issues = await reported { reporting in
      await forAll(Digits()).tries(50).allow("nondeterministic", "it counts its tries").check(
        reporting: reporting
      ) { digit in tries.add("\(digit)")
      }
    }
    #expect(issues.isEmpty)
    #expect(tries.all.count == 50)
  }

  @Test func aFailingTryIsReportedOnceWithItsMessageThenTheHeader() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
        #expect(digit < 5)
      }
    }
    #expect(
      try #require(issues.only) == """
        Expectation failed: (digit → 5) < 5

        aFailingTryIsReportedOnceWithItsMessageThenTheHeader() failed after 4 tries (seed 0x5eed)
          shrunk counterexample: 5
                         pin it: .example(5 as UInt64)
        """)
  }

  @Test func aThrownErrorFailsTheTryWithItsWords() async throws {
    struct Broken: Error {}
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { _ in throw Broken() }
    }
    #expect(try #require(issues.only).hasPrefix("Broken()\n\n"))
  }

  @Test func aThrowingExampleFailsWithItsWords() async throws {
    struct Broken: Error {}
    let issues = await reported { reporting in
      await forAll(Digits()).example(3).check(reporting: reporting) { _ in throw Broken() }
    }
    #expect(try #require(issues.only).hasPrefix("Broken()\n\n"))
  }

  @Test func requireIsReportedByItsIssueNotTwice() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
        try #require(digit > 100)
      }
    }
    #expect(try #require(issues.only).hasPrefix("Expectation failed: (digit → "))
  }

  @Test func theSameSeedDrawsTheSameTries() async {
    func drawn() async -> [String] {
      let seen = Seen()
      _ = await reported { reporting in
        await forAll(Digits()).seed(7).tries(30).check(reporting: reporting) { digit in
          seen.add("\(digit)")
        }
      }
      return seen.all
    }
    let first = await drawn()
    #expect(await drawn() == first)
    #expect(Set(first).count > 1)
  }

  @Test func examplesRunFirstAndDontCountTowardTheTries() async {
    let seen = Seen()
    let digits = forAll(Digits()).example(70).example(80).tries(3).allow(
      "nondeterministic", "it counts its tries")
    _ = await reported { reporting in
      await digits.check(reporting: reporting) { digit in seen.add("\(digit)") }
    }
    #expect(seen.all.count == 5)
    #expect(Array(seen.all.prefix(2)) == ["70", "80"])
  }

  @Test func aFailingExampleSaysWhichAndNoSeed() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).example(1).example(70).check(reporting: reporting) { digit in
        #expect(digit < 10)
      }
    }
    let report = try #require(issues.only)
    #expect(
      report.hasSuffix(
        "aFailingExampleSaysWhichAndNoSeed() failed on example 2 of 2\n  counterexample: 70"))
  }

  @Test func severalDrawsAreShownInOrder() async throws {
    let issues = await reported { reporting in
      await forAll(Digits(), Digits()).example(3, 4).check(reporting: reporting) { first, second in
        #expect(first > second)
      }
    }
    #expect(try #require(issues.only).hasSuffix("counterexample: 3, 4"))
  }

  @Test func severalDrawsAreDrawnEachTry() async {
    let seen = Seen()
    let pairs = forAll(Digits(), Digits()).seed(9).tries(40).allow(
      "nondeterministic", "it counts its tries")
    _ = await reported { reporting in
      await pairs.check(reporting: reporting) { first, second in seen.add("\(first) \(second)") }
    }
    #expect(seen.all.count == 40)
    #expect(seen.all.contains { pair in pair.split(separator: " ").count == 2 })
    #expect(Set(seen.all).count > 1)
  }

  @Test func anIssuesCommentIsInTheMessage() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).example(9).check(reporting: reporting) { digit in
        #expect(digit < 5, "too big")
      }
    }
    #expect(try #require(issues.only).hasPrefix("Expectation failed: (digit → 9) < 5\ntoo big\n\n"))
  }

  @Test func anAssumedTryIsDiscardedAndAnotherDrawn() async {
    let seen = Seen()
    let issues = await reported { reporting in
      await forAll(Digits()).seed(3).tries(20).allow("nondeterministic", "it counts its tries")
        .check(reporting: reporting) { digit in
          try assume(digit != 0)
          seen.add("\(digit)")
        }
    }
    #expect(issues.isEmpty)
    #expect(seen.all.count == 20)
    #expect(!seen.all.contains("0"))
  }

  @Test func tooManyDiscardsGiveUpSayingWhy() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).tries(2).check(reporting: reporting) { _ in try assume(false) }
    }
    #expect(
      try #require(issues.only) == """
        proptastic: tooManyDiscardsGiveUpSayingWhy() gave up after 21 tries: assume rejected 100% \
        of them (21), so only 0 were checked.
        Build values that meet it, in place of discarding the rest: combine domains so every value \
        qualifies, as in
          forAll(domain(integers(), integers()) { a, b in (min(a, b), max(a, b)) })
        """)
  }
}

extension Array {
  /// The one element, or nil when there are none or several.
  var only: Element? { count == 1 ? first : nil }
}

/// The public `check` records its report as an issue of the running test, at the line of
/// `forAll(…)` (S7). Swift Testing can only show that as a known issue, and the test passes with
/// it, as mutastic-swift reads it from 1.5.4.
@Suite struct ReportedAsAnIssueTests {
  @Test func aFailureIsAnIssueOfTheRunningTestAtThePropertysLine() async {
    let nine = forAll(Digits(), filePath: outsideAnyPackage).example(9)
    let here = SourceLocation(
      fileID: #fileID, filePath: outsideAnyPackage, line: #line - 2, column: 1)
    await withKnownIssue {
      await nine.check { digit in #expect(digit < 5) }
    } matching: { issue in
      issue.sourceLocation == here
        && issue.comments.first?.rawValue.contains("failed on example 1 of 1") == true
    }
  }
}

@Suite struct RefusedDomainTests {
  @Test func aDomainWithNoValuesIsSaidInPlaceOfRunning() async throws {
    let tries = Seen()
    let issues = await reported { reporting in
      await forAll(integers().atLeast(3).atMost(2)).check(reporting: reporting) { number in
        tries.add("\(number)")
      }
    }
    #expect(try #require(issues.only).hasPrefix("proptastic: integers().atLeast(3).atMost(2) has"))
    #expect(tries.all.isEmpty)
  }
}

@Suite struct DiscardedByADomainTests {
  @Test func aFilterThatKeepsNothingGivesUpNamingTheFilter() async throws {
    let issues = await reported { reporting in
      await forAll(booleans().filter { _ in false }).tries(2).check(reporting: reporting) { _ in }
    }
    #expect(
      try #require(issues.only).hasPrefix(
        "proptastic: aFilterThatKeepsNothingGivesUpNamingTheFilter() gave up after 21 tries: a "
          + "filter rejected 100% of them (21), so only 0 were checked."))
  }

  /// A set that can't reach its least size gives up naming itself.
  @Test func aSetShortOfItsSizeGivesUpNamingItself() async throws {
    let issues = await reported { reporting in
      await forAll(sets(booleans()).ofSize(3)).tries(1).check(reporting: reporting) { _ in }
    }
    #expect(try #require(issues.only).contains("gave up after 11 tries: sets(…) rejected 100%"))
  }

  /// A domain refused only once drawn, inside your own, is said when a try draws it.
  @Test func aDomainRefusedInsideYourOwnIsSaidWhenDrawn() async throws {
    let refused = domain { source in source.draw(integers().atLeast(1).atMost(0)) }
    let issues = await reported { reporting in
      await forAll(refused).check(reporting: reporting) { _ in }
    }
    #expect(try #require(issues.only).hasPrefix("proptastic: integers().atLeast(1).atMost(0)"))
  }

  @Test func aRefusalAmongSeveralDrawsIsSaid() async throws {
    let property = forAll(booleans(), integers().atLeast(1).atMost(0))
    let issues = await reported { reporting in
      await property.check(reporting: reporting) { flag, number in _ = (flag, number) }
    }
    #expect(try #require(issues.only).hasPrefix("proptastic: integers().atLeast(1).atMost(0)"))
  }

  /// A domain that can't draw at all, as `elements` of nothing, is said before any try draws it.
  @Test func aDomainThatCantDrawIsSaidBeforeAnyTry() async throws {
    let issues = await reported { reporting in
      await forAll(elements([Int]())).check(reporting: reporting) { _ in }
    }
    #expect(try #require(issues.only) == "proptastic: elements(…) needs at least one value")
  }

}
