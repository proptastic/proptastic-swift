#if canImport(XCTest) && canImport(Darwin)
  import Foundation
  import Testing
  import XCTest

  /// In a child started as xcodebuild's test runner to replay a crash (S10): runs the one Swift
  /// Testing test `Children.test` picks, as SwiftPM runs one, before XCTest runs any test of its
  /// own, then ends the process with its status. A runner started without xcodebuild's session
  /// runs XCTest's tests alone, never Swift Testing's.
  final class ReplayingAlone: NSObject, XCTestObservation, @unchecked Sendable {
    private let filter: String

    init(filter: String) {
      self.filter = filter
    }

    func testBundleWillStart(_ testBundle: Bundle) {
      var arguments = __CommandLineArguments_v0()
      arguments.filter = [filter]
      let picked = arguments
      Task.detached {
        let status: CInt = await __swiftPMEntryPoint(passing: picked)
        exit(status)
      }
      // The main thread serves the main actor until the test has run and ended the process.
      dispatchMain()
    }
  }
#endif
