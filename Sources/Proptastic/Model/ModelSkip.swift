import Testing

/// How a test is skipped whose Lean model can't start (decision 179), as the `modelSkip` binding
/// (E35) says: Swift Testing cancels it from Swift 6.3, which it reports as skipped; on Swift 6.2,
/// which can't skip a test once it has started, the line is a known issue, so the test passes
/// with it shown.
enum ModelSkip {
  /// Skips the Swift Testing test running now, saying `line` at `origin`, where `forAll(…)` is.
  /// Where none is, as under XCTest, which skips a test only by an error its method throws, and
  /// `follows` throws none, the line goes to `telling`, the test's standard output, and the test
  /// passes with it shown.
  static func skip(
    _ line: String, at origin: Origin, telling: (String) -> Void = { line in print(line) }
  ) {
    guard Test.current != nil else { return telling(line) }
    let place = SourceLocation(
      fileID: origin.fileID, filePath: origin.filePath, line: origin.line, column: 1)
    #if compiler(>=6.3)
      // Cancelling marks the test skipped before it throws; what it throws only unwinds, and
      // `follows` returns instead.
      _ = try? Test.cancel(Comment(rawValue: line), sourceLocation: place)
    #else
      withKnownIssue {
        Issue.record(Comment(rawValue: line), sourceLocation: place)
      }
    #endif
  }
}
