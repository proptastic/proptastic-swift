import Foundation
import Testing

@testable import Proptastic

/// The line a failure ends with when a draw has no name (decision 187).
private let secondHasNoName = #"  ! value 2 of 3 has no name: name its domain with .named("…")"#

/// Cents from 0 to 1,000, named, then any string and a digit, neither named.
private func centsNamedAlone() -> Property<Int, String, Int> {
  forAll(
    integers(Int.self).atLeast(0).atMost(1_000).named("cents"), strings(),
    integers(Int.self).atLeast(0).atMost(9)
  ).seed(0x5eed)
}

/// A draw the failure has no name for is said as which of how many, `value 2 of 3`, and the
/// failure ends with a line saying how to name it (decision 187). A closure's parameter names
/// can't be read, so a draw has a name only where `.named(…)` gives it one.
@Suite struct DrawsWithNoNameTests {
  @Test func aDrawWithNoNameIsWhichOfHowMany() async throws {
    let issues = await reported { reporting in
      await centsNamedAlone().check(reporting: reporting) { cents, _, _ in
        #expect(cents < 100)
      }
    }
    let report = try #require(issues.only)
    #expect(report.contains("\n          fails for any: value 2 of 3, value 3 of 3\n"))
    #expect(report.hasSuffix(#"pin it: .example(/* cents */ 100, "", 0)"# + "\n" + secondHasNoName))
  }

  @Test func theEventSaysWhichOfHowManyToo() async throws {
    let package = try Package()
    let check: (Int, String, Int) throws -> Void = { cents, _, _ in #expect(cents < 100) }
    _ = await reported { reporting in
      await centsNamedAlone().check(
        reporting: reporting, keeping: package.origin, launch: [:], check)
    }
    let event = try package.event()
    #expect(event["failsForAny"] as? [String] == ["value 2 of 3", "value 3 of 3"])
    #expect(try #require(event["rendered"] as? String).hasSuffix(secondHasNoName))
    let counterexample = try #require(event["counterexample"] as? [String: Any])
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.map { value in value["name"] as? String } == ["cents", nil, nil])
  }

  @Test func theLineNamesTheFirstDrawWithNoNameThoughEachMattered() async throws {
    let issues = await reported { reporting in
      await forAll(Digits(), Digits()).seed(0x5eed).check(reporting: reporting) { first, second in
        #expect(first != second)
      }
    }
    let report = try #require(issues.only)
    #expect(!report.contains("fails for any"))
    #expect(
      report.hasSuffix(
        "\n" + #"  ! value 1 of 2 has no name: name its domain with .named("…")"#))
  }

  @Test func drawsWithNamesNeedNoLine() async throws {
    let issues = await reported { reporting in
      let named = forAll(Digits().named("cents"), strings().named("note")).seed(0x5eed)
      await named.check(reporting: reporting) { cents, _ in #expect(cents < 5) }
    }
    let report = try #require(issues.only)
    #expect(report.contains("fails for any: note\n"))
    #expect(!report.contains("has no name"))
  }

  @Test func oneDrawIsTheValueAndNeedsNoLine() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { _ in try broke() }
    }
    let report = try #require(issues.only)
    #expect(report.contains("fails for any: the value"))
    #expect(!report.contains("has no name"))
  }

  @Test func aPinnedExampleNeedsNoLine() async throws {
    let issues = await reported { reporting in
      let pinned = forAll(Digits(), Digits()).example(5, 0).tries(0)
      await pinned.check(reporting: reporting) { cents, _ in #expect(cents < 5) }
    }
    let report = try #require(issues.only)
    #expect(report.contains("failed on example 1 of 1"))
    #expect(!report.contains("has no name"))
  }

  @Test func aFlakyFailureEndsWithTheLineAfterItsOwn() async throws {
    let calls = Calls()
    let reports = await reported { reporting in
      guard let run = try? seeded(reporting) else { return }
      let pair = forAll(Digits(), Digits())
      var caught = foundSeven
      caught.found.choices = Choices(under(9, [7, 0]))
      caught.values = [7 as UInt64, 0 as UInt64]
      await pair.failed(caught, run) { _, _ in
        if calls.next() < 0 { throw Broke() }
      }
    }
    let report = try #require(reports.only)
    #expect(report.contains("A pinned example will be flaky too.\n  ! value 1 of 2 has no name"))
  }

  @Test func aSavedCounterexampleEndsWithTheLine() async throws {
    let package = try Package()
    let pair = forAll(Digits(), Digits())
    let check: (UInt64, UInt64) throws -> Void = { cents, _ in #expect(cents < 5) }
    _ = await reported { reporting in
      await pair.seed(0x5eed).check(
        reporting: reporting, keeping: package.origin, launch: [:], check)
    }
    let again = await reported { reporting in
      await pair.seed(1).check(reporting: reporting, keeping: package.origin, launch: [:], check)
    }
    let report = try #require(again.only)
    #expect(report.contains("failed on its saved counterexample (seed 0x5eed)"))
    #expect(report.hasSuffix(#"  ! value 1 of 2 has no name: name its domain with .named("…")"#))
  }

  @Test func theSizesTableSaysWhichOfHowMany() async throws {
    let pair = forAll(Digits().named("cents"), lists(Digits())).seed(0x5eed)
    let said = await told(pair) { cents, digits in
      classify(digits.isEmpty, "empty")
      #expect(cents < 5)
    }
    let report = try #require(said.issues.only)
    let sizes = try #require(report.range(of: "\n\n  sizes"))
    #expect(report[sizes.lowerBound...].contains("\n  value 2 of 2 "))
    #expect(!report[sizes.lowerBound...].contains("has no name"))
  }

  @Test func theLineNamesTheFirstDrawWithNoNameThatFailsForAny() async throws {
    let issues = await reported { reporting in
      let three = forAll(Digits(), Digits(), Digits()).seed(0x5eed)
      await three.check(reporting: reporting) { cents, _, _ in #expect(cents < 5) }
    }
    let report = try #require(issues.only)
    #expect(report.contains("\n          fails for any: value 2 of 3, value 3 of 3\n"))
    #expect(report.hasSuffix(secondHasNoName))
  }

  @Test func whereFailsForAnyNamesNoDrawWithNoNameTheLineNamesTheFirst() async throws {
    let issues = await reported { reporting in
      let pair = forAll(Digits(), Digits().named("note")).seed(0x5eed)
      await pair.check(reporting: reporting) { cents, _ in #expect(cents < 5) }
    }
    let report = try #require(issues.only)
    #expect(report.contains("\n          fails for any: note\n"))
    #expect(
      report.hasSuffix(
        "\n" + #"  ! value 1 of 2 has no name: name its domain with .named("…")"#))
  }

  @Test func theLineNamesTheDrawFailsForAnyNames() async throws {
    let issues = await reported { reporting in
      let three = forAll(Digits(), strings(), Digits()).seed(0x5eed)
      await three.check(reporting: reporting) { first, _, last in #expect(first != last) }
    }
    let report = try #require(issues.only)
    #expect(report.contains(#"shrunk counterexample: 0, "", 0"# + "\n"))
    #expect(report.contains("\n          fails for any: value 2 of 3\n"))
    #expect(report.hasSuffix(secondHasNoName))
  }

  @Test func whereFailsForAnyNamesOnlyANamedDrawTheLineNamesTheFirst() async throws {
    let issues = await reported { reporting in
      let three = forAll(Digits(), strings().named("note"), Digits()).seed(0x5eed)
      await three.check(reporting: reporting) { first, _, last in #expect(first != last) }
    }
    let report = try #require(issues.only)
    #expect(report.contains("\n          fails for any: note\n"))
    #expect(
      report.hasSuffix(
        "\n" + #"  ! value 1 of 3 has no name: name its domain with .named("…")"#))
  }

  @Test func theLineIsWhereAFirstDrawHasNoName() {
    #expect(unnamedWarning([nil]) == nil)
    #expect(unnamedWarning(["cents", "note"]) == nil)
    #expect(unnamedWarning([]) == nil)
    #expect(
      unnamedWarning(["cents", nil, nil])
        == #"value 2 of 3 has no name: name its domain with .named("…")"#)
    #expect(drawName(0, of: []) == "the value")
    #expect(
      unnamedWarning([nil, "note", nil, nil], free: [1, 2, 3])
        == #"value 3 of 4 has no name: name its domain with .named("…")"#)
    #expect(
      unnamedWarning([nil, "note", nil], free: [1])
        == #"value 1 of 3 has no name: name its domain with .named("…")"#)
  }
}
