- **A failing property in a nested XCTest class prints a rerun line that runs it on a Mac.** XCTest
  there selects a class declared inside another type, or named with `@objc(…)`, only by its
  runtime name, `_TtCC11SorterTests7XCOuter7XCInner`, so the line ran no test and passed. Under
  `xcodebuild` the line's `-only-testing` now names that class. Under SwiftPM no `swift test
  --filter` selects it, so the line runs the test bundle with `xcrun xctest -XCTest
  '<runtime class>/<method>' <bundle>`; every other test keeps its `swift test --filter` line.
