import Testing
import XCTest

/// The current XCTest case, as a library would learn it with no help from the test.
final class Current: NSObject, XCTestObservation, @unchecked Sendable {
  static let shared: Current = {
    let current = Current()
    XCTestObservationCenter.shared.addTestObserver(current)
    return current
  }()
  var testCase: XCTestCase?
  var failures: [String] = []
  func testCaseWillStart(_ testCase: XCTestCase) { self.testCase = testCase }
  func testCaseDidFinish(_ testCase: XCTestCase) { self.testCase = nil }
  func testCase(
    _ testCase: XCTestCase, didFailWithDescription description: String, inFile filePath: String?,
    atLine lineNumber: Int
  ) { failures.append(description) }
}

// Registered before any test runs, as a library's first use would be too late for the first test.
let registered: Void = { _ = Current.shared }()

final class XCTestCheckTests: XCTestCase {
  override class func setUp() { _ = registered }

  func testIdentity() {
    print("SS1 xctest identity name=\(name) observed=\(Current.shared.testCase?.name ?? "-")")
  }

  /// An XCTAssert failure inside a try: does an observer see it, and can a library stop it
  /// counting against the test?
  func testAssertSeen() {
    let before = Current.shared.failures.count
    XCTExpectFailure_like { XCTAssertEqual(1, 2, "inside a try") }
    print("SS1 xctest observer saw \(Current.shared.failures.count - before) failure(s)")
  }

  /// `#expect` inside an XCTest method (Swift 6.3's interop).
  func testExpectInsideXCTest() {
    let before = Current.shared.failures.count
    #expect(1 == 2, "expect inside XCTest")
    print("SS1 xctest #expect seen by observer: \(Current.shared.failures.count - before)")
  }

  func XCTExpectFailure_like(_ body: () -> Void) { body() }
}
