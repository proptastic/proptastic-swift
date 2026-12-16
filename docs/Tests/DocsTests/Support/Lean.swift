// Lean's models for the pages that follow them: Lean isn't on every machine, so those pages are
// checked only where Lake is, on the PATH or where elan puts it.
import Foundation
import Testing

/// Lean's `lake`, on the PATH or in `~/.elan/bin`; none where Lean isn't installed.
let lake: URL? = {
  let environment = ProcessInfo.processInfo.environment
  let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
  let home = environment["HOME"].map { home in ["\(home)/.elan/bin"] } ?? []
  return (path + home).map { folder in URL(fileURLWithPath: folder).appending(path: "lake") }
    .first { place in FileManager.default.isExecutableFile(atPath: place.path) }
}()

/// `models/lean`, copied where Lake may write, under `name`, and built there: the models'
/// folder a page's runs are given, as `PROPTASTIC_MODELS`.
func leanModels(_ name: String, lake: URL) throws -> String {
  let files = FileManager.default
  let models = files.temporaryDirectory.appending(path: "proptastic-docs-\(name)-models")
  let project = models.appending(path: "lean")
  try? files.removeItem(at: models)
  try files.createDirectory(at: project, withIntermediateDirectories: true)
  let source = Docs.root.appending(path: "models/lean")
  for file in try files.contentsOfDirectory(atPath: source.path) {
    var folder: ObjCBool = false
    let from = source.appending(path: file)
    guard files.fileExists(atPath: from.path, isDirectory: &folder), !folder.boolValue else {
      continue
    }
    try files.copyItem(at: from, to: project.appending(path: file))
  }
  try built(project, lake: lake)
  return models.path
}

/// Runs `lake build` in `project`, recording an issue, with what it said, if it fails.
private func built(_ project: URL, lake: URL) throws {
  let build = Process()
  build.executableURL = lake
  build.arguments = ["build"]
  build.currentDirectoryURL = project
  let said = Pipe()
  build.standardOutput = said
  build.standardError = said
  try build.run()
  let output = said.fileHandleForReading.readDataToEndOfFile()
  build.waitUntilExit()
  #expect(
    build.terminationStatus == 0,
    "lake build failed:\n\(String(bytes: output, encoding: .utf8) ?? "")")
}
