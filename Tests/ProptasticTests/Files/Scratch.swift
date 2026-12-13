import Foundation

@testable import Proptastic

/// A new, empty folder of a test's own under the system's temporary folder, standing for
/// proptastic's directory or a package: no test reads what another, or an earlier run, left.
func scratch() -> URL {
  let folder = FileManager.default.temporaryDirectory
    .appendingPathComponent("proptastic-tests-\(UUID().uuidString)")
  try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}

/// The text of `file`, nil when it can't be read.
func contents(_ file: URL) -> String? {
  try? String(contentsOf: file, encoding: .utf8)
}

/// Writes `text` to `file`, making the folders above it.
func written(_ text: String, to file: URL) throws {
  try FileManager.default.createDirectory(
    at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
  try Data(text.utf8).write(to: file)
}

/// Choices from their text, which the tests write right.
func choices(_ text: String) throws -> Choices {
  try Choices(parsing: text)
}
