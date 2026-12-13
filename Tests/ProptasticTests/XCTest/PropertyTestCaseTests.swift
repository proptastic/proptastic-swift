import Testing
import XCTest

@testable import Proptastic

/// Properties under XCTest, in a class that inherits `PropertyTestCase`: each test passes only
/// when no try's failure reached XCTest, as any that did would fail it.
final class PropertyTestCaseTests: PropertyTestCase {
  func testAFailingAssertionFailsTheTryAndOnlyTheReportIsSaid() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
        XCTAssertLessThan(digit, 5)
      }
    }
    XCTAssertEqual(issues.count, 1)
    let lines = try XCTUnwrap(issues.first).split(separator: "\n")
    let failed = try XCTUnwrap(lines.first)
    XCTAssertTrue(failed.hasPrefix(#"XCTAssertLessThan failed: ("5") is not less than ("5")"#))
    XCTAssertTrue(
      lines.contains(
        "testAFailingAssertionFailsTheTryAndOnlyTheReportIsSaid failed after 4 tries (seed 0x5eed)")
    )
    XCTAssertTrue(lines.contains("  shrunk counterexample: 5"))
  }

  func testAnExpectFailsTheTrySayingToUseAnAssertion() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
        #expect(digit < 5)
      }
    }
    let said = try XCTUnwrap(issues.first)
    XCTAssertEqual(issues.count, 1)
    XCTAssertTrue(said.hasPrefix("Expectation failed: (digit → 5) < 5\n" + Tried.lostUnderXCTest))
    XCTAssertTrue(said.contains("  shrunk counterexample: 5"))
  }

  func testARequireFailsTheTrySayingToUseAnAssertion() async throws {
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
        try #require(digit < 5, "small")
      }
    }
    let said = try XCTUnwrap(issues.first)
    XCTAssertTrue(
      said.hasPrefix("Expectation failed: (digit → 5) < 5\nsmall\n" + Tried.lostUnderXCTest))
  }

  func testAPassingPropertySaysNothing() async {
    let issues = await reported { reporting in
      await forAll(Digits()).check(reporting: reporting) { digit in XCTAssertLessThan(digit, 10) }
    }
    XCTAssertEqual(issues, [])
  }
}

#if !canImport(Darwin)
  /// A case's run that keeps each failure saying `kept:` from XCTest, so a test can see a failure
  /// reach XCTest without failing.
  final class KeepingRun: XCTestCaseRun {
    static let kept = Seen()

    override func recordFailure(
      withDescription description: String, inFile filePath: String?, atLine lineNumber: Int,
      expected: Bool
    ) {
      guard description.hasPrefix("kept:") else {
        return super.recordFailure(
          withDescription: description, inFile: filePath, atLine: lineNumber, expected: expected)
      }
      KeepingRun.kept.add("\(description) at \(filePath ?? "-"):\(lineNumber)")
    }
  }

  /// A report outside any try, under XCTest: recorded on the running case, at the property's place.
  final class ReportedOnCaseTests: PropertyTestCase {
    override var testRunClass: AnyClass? { KeepingRun.self }

    func testAReportIsRecordedOnTheRunningCaseAtItsPlace() {
      let place = Origin(fileID: "M/F.swift", filePath: "/p/F.swift", line: 7)
      Reporting.issues(at: place).say("kept: reported")
      XCTAssertEqual(KeepingRun.kept.all, ["kept: reported at /p/F.swift:7"])
    }
  }
#endif

/// Properties under XCTest in a class that doesn't inherit `PropertyTestCase`.
final class PlainCaseTests: XCTestCase {
  func testTheRunIsKeyedOnTheMethodInItsClass() throws {
    let tested = try XCTUnwrap(Tested.current)
    XCTAssertNil(tested.test)
    XCTAssertEqual(tested.name, "testTheRunIsKeyedOnTheMethodInItsClass")
    XCTAssertEqual(
      Kept.identity(of: tested.id).id,
      "ProptasticTests.PlainCaseTests/testTheRunIsKeyedOnTheMethodInItsClass")
    XCTAssertEqual(tested.id.isMethod, true)
  }

  func testAThrowFailsTheTry() async throws {
    struct Broken: Error {}
    let issues = await reported { reporting in
      await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
        if digit >= 5 { throw Broken() }
      }
    }
    let lines = try XCTUnwrap(issues.first).split(separator: "\n")
    XCTAssertEqual(issues.count, 1)
    XCTAssertEqual(
      lines.dropFirst().first, "testAThrowFailsTheTry failed after 1 try (seed 0x5eed)")
  }
}
