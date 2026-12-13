import Foundation
import Testing

/// The try running now under XCTest, which takes each failure a `PropertyTestCase` records while
/// it runs. XCTest runs one case at a time in a process, and a property one try at a time.
final class CurrentTry: @unchecked Sendable {
  static let shared = CurrentTry()
  private let lock = NSLock()
  private var tried: Tried?

  /// Runs `body` with `tried` taking what a `PropertyTestCase` records.
  func around(_ tried: Tried, _ body: () -> Void) {
    lock.withLock { self.tried = tried }
    defer { lock.withLock { self.tried = nil } }
    body()
  }

  /// Gives the try running now `said`, recorded at `place`: whether one was running to take it.
  func took(_ said: String, at place: String?) -> Bool {
    guard let tried = lock.withLock({ tried }) else { return false }
    tried.record(said, at: place)
    return true
  }
}

extension Tried {
  /// What a Swift Testing issue under XCTest says beside its own words (S8): `#expect` and
  /// `#require` there are lost, and the test would pass on a check nobody saw.
  static let lostUnderXCTest =
    "proptastic: under XCTest, #expect and #require inside check are lost and the test would "
    + "pass: use an XCTAssert… or a throw there"

  /// Runs the try under XCTest: a failure a `PropertyTestCase` records fails it, and so does an
  /// issue Swift Testing records, which XCTest would never see, saying so.
  func runUnderXCTest() {
    CurrentTry.shared.around(self) {
      withKnownIssue(isIntermittent: true) {
        run()
      } matching: { issue in
        self.record(issue, adding: Self.lostUnderXCTest)
        return true
      }
    }
  }
}
