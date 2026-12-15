#if canImport(XCTest)
  import Foundation
  import XCTest

  /// The XCTest case running now, as XCTest tells the observer proptastic registers when it loads
  /// (the `identity` binding, E2): XCTest has no other way to ask. XCTest runs one case at a time
  /// in a process, so one is enough.
  final class CaseObserver: NSObject, XCTestObservation, @unchecked Sendable {
    static let shared = CaseObserver()
    private let lock = NSLock()
    private var running: XCTestCase?

    /// The case running now, if one is.
    var current: XCTestCase? { lock.withLock { running } }

    func testCaseWillStart(_ testCase: XCTestCase) {
      lock.withLock { running = testCase }
    }

    func testCaseDidFinish(_ testCase: XCTestCase) {
      lock.withLock { running = nil }
    }
  }
#endif

/// Registers proptastic's observer of XCTest's cases, where there's XCTest. `ProptasticLoad`
/// calls it as the library loads, before any test starts.
@_cdecl("proptastic_observe_xctest")
func observeXCTest() {
  #if canImport(XCTest)
    XCTestObservationCenter.shared.addTestObserver(CaseObserver.shared)
  #endif
  #if canImport(XCTest) && canImport(Darwin)
    if let filter = ProcessInfo.processInfo.environment[Children.test] {
      XCTestObservationCenter.shared.addTestObserver(ReplayingAlone(filter: filter))
    }
  #endif
}

extension Tested {
  /// The XCTest case running now, as proptastic's observer saw it start; nil when none is, or
  /// where there's no XCTest.
  static var runningCase: Tested? {
    #if canImport(XCTest)
      CaseObserver.shared.current.map { testCase in
        Tested(case: testCase.name, of: String(reflecting: type(of: testCase)))
      }
    #else
      nil
    #endif
  }
}

/// Records `text` as a failure of the XCTest case running now, at `origin`, which XCTest shows as
/// the failure's place: whether a case was running to record it.
func recordedOnCase(_ text: String, at origin: Origin) -> Bool {
  #if canImport(XCTest)
    guard let testCase = CaseObserver.shared.current else { return false }
    #if canImport(Darwin)
      // Apple's XCTest records an issue, with its place: off the main thread, on the main
      // thread's next turn.
      let place = XCTSourceCodeLocation(filePath: origin.filePath, lineNumber: origin.line)
      let context = XCTSourceCodeContext(location: place)
      testCase.record(
        XCTIssue(type: .assertionFailure, compactDescription: text, sourceCodeContext: context))
    #else
      testCase.recordFailure(
        withDescription: text, inFile: origin.filePath, atLine: origin.line, expected: true)
    #endif
    return true
  #else
    return false
  #endif
}
