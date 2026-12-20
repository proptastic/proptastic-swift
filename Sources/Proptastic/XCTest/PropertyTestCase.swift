#if canImport(XCTest)
  import XCTest

  /// The class an XCTest test class inherits to run properties (S9): an `XCTAssert…` that fails
  /// inside `check` fails that try, and only the failure proptastic reports is recorded, at the
  /// property's line, as under Swift Testing.
  ///
  /// ```swift
  /// import XCTest
  ///
  /// final class SortTests: PropertyTestCase {
  ///   func testSortKeepsSize() async {
  ///     await forAll(lists(integers(Int.self))).check { xs in
  ///       XCTAssertEqual(xs.sorted().count, xs.count)
  ///     }
  ///   }
  /// }
  /// ```
  ///
  /// XCTest counts an assertion's failure through the case's own record, which only the test's
  /// class can override: an observer sees each failure but can't stop it counting. In a class that
  /// doesn't inherit this one, a try fails only by throwing, so `XCTUnwrap` and a thrown error
  /// still work there.
  open class PropertyTestCase: XCTestCase {
    /// `said`, led by the line of the test the assertion is on, read from `path`, where it can be
    /// (decision 191): XCTest's own message says the values, not what was asserted.
    static func led(_ said: String, path: String?, line: Int) -> String {
      let width = lineWidth(columns: ProcessInfo.processInfo.environment["COLUMNS"])
      guard let path, let shown = SourceLine.at(path: path, line: line, width: width) else {
        return said
      }
      return shown + "\n" + said
    }

    #if canImport(Darwin)
      /// An issue recorded inside a try goes to that try, which fails; any other, to XCTest. Apple's
      /// XCTest calls this on the main thread, where a try runs on a Mac.
      override open func record(_ issue: XCTIssue) {
        let location = issue.sourceCodeContext.location
        let place = location.map { place in "\(place.fileURL.path):\(place.lineNumber)" }
        let said = Self.led(
          issue.compactDescription, path: location?.fileURL.path, line: location?.lineNumber ?? 0)
        if !CurrentTry.shared.took(said, at: place) {
          super.record(issue)
        }
      }
    #else
      /// A failure recorded inside a try goes to that try, which fails; any other, to XCTest.
      override open func recordFailure(
        withDescription description: String, inFile filePath: String, atLine lineNumber: Int,
        expected: Bool
      ) {
        let said = Self.led(description, path: filePath, line: lineNumber)
        if !CurrentTry.shared.took(said, at: "\(filePath):\(lineNumber)") {
          super.recordFailure(
            withDescription: description, inFile: filePath, atLine: lineNumber, expected: expected)
        }
      }
    #endif
  }
#endif
