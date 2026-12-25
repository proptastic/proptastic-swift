import Testing
import XCTest

@testable import Proptastic

/// A `PropertyTestCase` whose own assertions reach XCTest straight through its run, never
/// through `PropertyTestCase`'s record, so a fault there can't hide a failing assertion of the
/// test's: only what a property records while `property` runs goes through it.
class AssertingPropertyTestCase: PropertyTestCase {
  private var inProperty = false

  /// Runs `body`, what it records going through `PropertyTestCase`, as in any test.
  func property<Result>(_ body: () async -> Result) async -> Result {
    inProperty = true
    defer { inProperty = false }
    return await body()
  }

  #if canImport(Darwin)
    override func record(_ issue: XCTIssue) {
      if inProperty {
        super.record(issue)
      } else {
        testRun?.record(issue)
      }
    }
  #else
    override func recordFailure(
      withDescription description: String, inFile filePath: String, atLine lineNumber: Int,
      expected: Bool
    ) {
      if inProperty {
        super.recordFailure(
          withDescription: description, inFile: filePath, atLine: lineNumber, expected: expected)
      } else {
        (testRun as? XCTestCaseRun)?.recordFailure(
          withDescription: description, inFile: filePath, atLine: lineNumber, expected: expected)
      }
    }
  #endif
}

/// Properties under XCTest, in a class that inherits `PropertyTestCase`: each test passes only
/// when no try's failure reached XCTest, as any that did would fail it.
final class PropertyTestCaseTests: AssertingPropertyTestCase {
  func testAFailureWhoseLineCantBeReadIsSaidAlone() {
    XCTAssertEqual(PropertyTestCase.led("failed", path: nil, line: 1), "failed")
    XCTAssertEqual(
      PropertyTestCase.led("failed", path: "/no/such/SortTests.swift", line: 1), "failed")
  }

  func testAFailingAssertionFailsTheTryAndOnlyTheReportIsSaid() async throws {
    let line = #line + 4
    let issues = await property {
      await reported { reporting in
        await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
          XCTAssertLessThan(digit, 5)
        }
      }
    }
    XCTAssertEqual(issues.count, 1)
    let lines = try XCTUnwrap(issues.first).split(separator: "\n")
    // The line it failed on leads, read from this file (decision 191), then XCTest's message
    XCTAssertEqual(
      try XCTUnwrap(lines.first),
      "↳ XCTAssertLessThan(digit, 5)   PropertyTestCaseTests.swift:\(line)")
    let failed = lines[1]
    XCTAssertTrue(failed.hasPrefix(#"XCTAssertLessThan failed: ("5") is not less than ("5")"#))
    XCTAssertTrue(
      lines.contains(
        "testAFailingAssertionFailsTheTryAndOnlyTheReportIsSaid failed after 4 tries (seed 0x5eed)"
      )
    )
    XCTAssertTrue(lines.contains("  shrunk counterexample: 5"))
  }

  func testAnExpectFailsTheTrySayingToUseAnAssertion() async throws {
    let issues = await property {
      await reported { reporting in
        await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
          #expect(digit < 5)
        }
      }
    }
    let said = try XCTUnwrap(issues.first)
    XCTAssertEqual(issues.count, 1)
    XCTAssertTrue(
      said.hasPrefix("Expectation failed: (digit → 5) < 5\n" + (Tried.lostUnderXCTest ?? "")))
    // from 6.4 it isn't lost, so nothing says it is
    XCTAssertEqual(said.contains("are lost"), Tried.lostUnderXCTest != nil)
    XCTAssertTrue(said.contains("  shrunk counterexample: 5"))
  }

  func testARequireFailsTheTrySayingToUseAnAssertion() async throws {
    let issues = await property {
      await reported { reporting in
        await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { digit in
          try #require(digit < 5, "small")
        }
      }
    }
    let said = try XCTUnwrap(issues.first)
    XCTAssertTrue(
      said.hasPrefix("Expectation failed: (digit → 5) < 5\nsmall\n" + (Tried.lostUnderXCTest ?? ""))
    )
  }

  /// Swift 6.4 echoes each XCTest failure as a Swift Testing issue that says nothing, at column 1:
  /// it's no failure of its own, and one with a comment or at a column of its own is.
  func testOnlyTheEchoOfAnXCTestFailureIsLeftOut() async throws {
    func failures(_ comment: Comment?, column: Int) async -> [String] {
      let place = SourceLocation(
        fileID: "M/F.swift", filePath: "/p/F.swift", line: 7, column: column)
      return await property {
        await reported { reporting in
          await forAll(Digits()).seed(0x5eed).check(reporting: reporting) { _ in
            Issue.record(comment, sourceLocation: place)
          }
        }
      }
    }
    let echo = await failures(nil, column: 1)
    XCTAssertEqual(echo, [])
    let own = await failures(nil, column: 9)
    XCTAssertTrue(try XCTUnwrap(own.first).hasPrefix("Issue recorded\n"))
    let said = await failures("too big", column: 1)
    XCTAssertTrue(try XCTUnwrap(said.first).contains("too big\n"))
  }

  func testAPassingPropertySaysNothing() async {
    let issues = await property {
      await reported { reporting in
        await forAll(Digits()).check(reporting: reporting) { digit in XCTAssertLessThan(digit, 10)
        }
      }
    }
    XCTAssertEqual(issues, [])
  }

  /// A Lean model that can't start skips the property under XCTest too (decision 179), which
  /// skips a test only by an error its method throws, and `follows` throws none: the line is the
  /// test's output, and the test passes, as any failure recorded here would fail it.
  func testAnUnbuiltLeanModelIsToldAndTheTestPasses() async {
    let root = scratch()
    let place = Origin(fileID: "M/F.swift", filePath: "/p/F.swift", line: 7)
    let unbuilt = { (_: Settings) throws(ModelFailure) in
      try lean("Desk").started(in: root, models: root.appendingPathComponent("models"))
    }
    let told = Seen()
    await property {
      await forAll(Digits()).follows(reporting: .issues(at: place), starting: unbuilt) { $0 }
      var telling = Reporting.issues(at: place)
      telling.skip = { line in ModelSkip.skip(line, at: place) { told.add($0) } }
      await forAll(Digits()).follows(reporting: telling, starting: unbuilt) { $0 }
    }
    let project = root.appendingPathComponent("models/lean").standardizedFileURL.path
    XCTAssertEqual(
      told.all,
      [
        "proptastic: testAnUnbuiltLeanModelIsToldAndTheTestPasses skipped: couldn't start the "
          + "Lean model Desk, \(project)/.lake/build/bin/desk: run `lake build` in \(project), or "
          + "set PROPTASTIC_MODEL_UNAVAILABLE_SKIP=off to fail instead"
      ])
  }
}

/// A case's run that keeps each failure saying `kept:` from XCTest, so a test can see a failure
/// reach XCTest without failing.
final class KeepingRun: XCTestCaseRun {
  static let kept = Seen()

  #if canImport(Darwin)
    override func record(_ issue: XCTIssue) {
      guard issue.compactDescription.hasPrefix("kept:") else { return super.record(issue) }
      let place = issue.sourceCodeContext.location
      KeepingRun.kept.add(
        "\(issue.compactDescription) at \(place?.fileURL.path ?? "-"):\(place?.lineNumber ?? 0)")
    }
  #else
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
  #endif
}

/// A report outside any try, under XCTest: recorded on the running case, at the property's
/// place, and on to XCTest.
final class ReportedOnCaseTests: AssertingPropertyTestCase {
  override var testRunClass: AnyClass? { KeepingRun.self }

  func testAReportIsRecordedOnTheRunningCaseAtItsPlace() async {
    let place = Origin(fileID: "M/F.swift", filePath: "/p/F.swift", line: 7)
    await property { Reporting.issues(at: place).say("kept: reported") }
    let recorded = await property { recordedOnCase("kept: recorded", at: place) }
    XCTAssertTrue(recorded)
    let failures = await kept(2)
    XCTAssertEqual(failures, ["kept: reported at /p/F.swift:7", "kept: recorded at /p/F.swift:7"])
  }

  /// What the run has kept once it has `count` failures, or after a second: Apple's XCTest takes a
  /// failure recorded off the main thread as work for the main thread's next turn, not at once.
  private func kept(_ count: Int) async -> [String] {
    for _ in 0..<100 where KeepingRun.kept.all.count < count {
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return KeepingRun.kept.all
  }
}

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

  /// A case that finishes is no longer the one running.
  func testAFinishedCaseIsNoLongerRunning() {
    let observer = CaseObserver.shared
    let before = observer.current
    observer.testCaseDidFinish(self)
    let after = observer.current
    observer.testCaseWillStart(self)
    XCTAssertTrue(before === self)
    XCTAssertNil(after)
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
