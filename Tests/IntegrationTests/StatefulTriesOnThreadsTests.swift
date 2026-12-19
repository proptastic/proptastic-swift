import Foundation
import Testing

@testable import Proptastic

/// A count steps on threads share, guarded by its lock.
private final class Shared: @unchecked Sendable {
  private let lock = NSLock()
  private var value = 0

  func add(_ amount: Int) {
    lock.withLock { value += amount }
  }
}

/// Steps on a shared count: `add` and `read`.
private func sharedCount() -> Steps<Shared> {
  steps { Shared() }
    .step("add", integers(Int.self).atLeast(1).atMost(9)) { shared, amount in shared.add(amount) }
    .step("read") { shared in shared.add(0) }
}

/// The tries the manifest says `threaded` made, checked in a package of its own.
private func triesInTheManifest(_ threaded: ThreadedProperty<Shared>) async throws -> Int? {
  let root = FileManager.default.temporaryDirectory
    .appendingPathComponent("proptastic-tests-\(UUID().uuidString)")
  defer { try? FileManager.default.removeItem(at: root) }
  try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  try Data("// swift-tools-version: 6.2\n".utf8).write(
    to: root.appendingPathComponent("Package.swift"))
  let file = root.appendingPathComponent("Tests/SharedTests/SharedTests.swift")
  let origin = Origin(fileID: "SharedTests/SharedTests.swift", filePath: file.path, line: 12)
  await threaded.seed(0x5eed).check(
    reporting: Reporting(say: { said in Issue.record("\(said)") }, tell: { _ in }),
    keeping: origin)
  let manifest = root.appendingPathComponent(".build/proptastic/properties.json")
  let text = try String(contentsOf: manifest, encoding: .utf8)
  return Manifest.properties(text)?.only?.tries
}

/// Steps on threads keep 100 tries unless they say, as each try runs many schedules: the stateful
/// default, 500 for each step (decision 185), is for steps on one thread.
@Suite struct StatefulTriesOnThreadsTests {
  @Test func stepsOnThreadsKeepAHundred() async throws {
    #expect(try await triesInTheManifest(forAll(sharedCount()).threads(2)) == 100)
  }

  @Test func triesSaidBeforeTheThreadsCarryOver() async throws {
    #expect(try await triesInTheManifest(forAll(sharedCount()).tries(7).threads(2)) == 7)
  }
}
