- **Properties run under XCTest as well as Swift Testing.** In an `async` test method, `forAll`
  keys its stream on the method, `testSortKeepsSize`, and records its one failure on the running
  case at the line of `forAll(…)`. A class that inherits `PropertyTestCase` fails a try on a
  failing `XCTAssert…` and keeps every other try's failures from XCTest; in any class a throw
  fails a try, and an `#expect` or `#require`, which XCTest would never see, fails it saying to
  use an `XCTAssert…` or a throw. The rerun line runs the one method again,
  `swift test --filter '<Module>.<Class>/<method>$'`, or under `xcodebuild` with
  `-only-testing:<Target>/<Class>/<method>`. `check` no longer takes a `sourceLocation:`, so a
  file that uses XCTest alone needn't import Testing.
