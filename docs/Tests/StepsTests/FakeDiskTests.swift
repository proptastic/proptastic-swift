// The guide on testing a fake: a fake disk and a real one, given the same calls, and the call they
// answer differently.
import Foundation
import Proptastic
import Testing

// snippet: faking-disk
/// What the watchlist needs of a disk.
protocol Disk {
  mutating func create(_ file: String) throws
  mutating func append(_ line: String, to file: String) throws
  mutating func rename(_ from: String, to: String) throws
  func lines(of file: String) -> [String]
}
// end snippet

// snippet: faking-fake
/// A disk in memory, for fast tests.
struct FakeDisk: Disk {
  var files: [String: [String]] = [:]

  mutating func create(_ file: String) { files[file] = [] }

  mutating func append(_ line: String, to file: String) {
    files[file, default: []].append(line)
  }

  mutating func rename(_ from: String, to: String) {
    files[to] = files.removeValue(forKey: from)
  }

  func lines(of file: String) -> [String] { files[file] ?? [] }
}
// end snippet

/// A folder of its own, gone when nothing holds it.
final class Folder: Sendable {
  let url = FileManager.default.temporaryDirectory
    .appendingPathComponent("faking-\(UUID().uuidString)")

  init() {
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: url) }
}

// snippet: faking-real
/// A folder on the real disk.
struct RealDisk: Disk {
  let folder: Folder

  func path(_ file: String) -> URL {
    folder.url.appendingPathComponent(file)
  }

  func create(_ file: String) throws {
    try Data().write(to: path(file))
  }

  func append(_ line: String, to file: String) throws {
    if !FileManager.default.fileExists(atPath: path(file).path) {
      try create(file)
    }
    let end = try FileHandle(forWritingTo: path(file))
    try end.seekToEnd()
    try end.write(contentsOf: Data("\(line)\n".utf8))
    try end.close()
  }

  func rename(_ from: String, to: String) throws {
    try replace(path(to), with: path(from))
  }

  func lines(of file: String) -> [String] {
    let text = try? String(contentsOf: path(file), encoding: .utf8)
    return (text ?? "").split(separator: "\n").map(String.init)
  }
}

/// The system's own rename, which replaces what's there.
func replace(_ old: URL, with new: URL) throws {
  guard rename(new.path, old.path) == 0 else {
    throw CocoaError(.fileNoSuchFile)
  }
}
// end snippet

extension RealDisk: CustomStringConvertible {
  var description: String { "a folder" }
}

// snippet: faking-both
let fileNames = ["watchlist", "watchlist.new"]

/// A real disk and a fake one, given the same calls.
struct Both {
  var real: any Disk
  var fake: any Disk

  /// Makes the call on each, and checks a caller couldn't tell them apart.
  mutating func check(_ call: (inout any Disk) throws -> Void) {
    let answers = (real: said(call, &real), fake: said(call, &fake))
    #expect(answers.fake == answers.real)
    for file in fileNames {
      #expect(fake.lines(of: file) == real.lines(of: file))
    }
  }

  private func said(
    _ call: (inout any Disk) throws -> Void, _ disk: inout any Disk
  ) -> String {
    do {
      try call(&disk)
      return "worked"
    } catch {
      return "refused"
    }
  }
}
// end snippet

// snippet: faking-steps
/// The calls to make on both disks.
func calls(_ disks: Steps<Both>) -> Steps<Both> {
  let files = elements(fileNames)
  let symbols = elements("AAPL", "MSFT", "NVDA")
  return
    disks
    .step("create", files) { both, file in
      both.check { disk in try disk.create(file) }
    }
    .step("append", symbols, files) { both, symbol, file in
      both.check { disk in try disk.append(symbol, to: file) }
    }
    .step("rename", files, files) { both, from, to in
      both.check { disk in try disk.rename(from, to: to) }
    }
}
// end snippet

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: the page shows its failure"))
struct FakeDiskFailingTests {
  // snippet: faking-property
  @Test func theFakeDoesWhatTheRealDiskDoes() async {
    let disks = steps {
      Both(real: RealDisk(folder: Folder()), fake: FakeDisk())
    }
    await forAll(calls(disks)).check()
  }
  // end snippet
}

/// The fake, refusing what a real disk refuses.
struct FixedDisk: Disk {
  var files: [String: [String]] = [:]

  // snippet: faking-fixed
  mutating func rename(_ from: String, to: String) throws {
    guard let lines = files.removeValue(forKey: from) else {
      throw CocoaError(.fileNoSuchFile)
    }
    files[to] = lines
  }
  // end snippet

  mutating func create(_ file: String) { files[file] = [] }

  mutating func append(_ line: String, to file: String) {
    files[file, default: []].append(line)
  }

  func lines(of file: String) -> [String] { files[file] ?? [] }
}

@Suite struct FakeDiskTests {
  @Test func theFixedFakeDoesWhatTheRealDiskDoes() async {
    let disks = steps { Both(real: RealDisk(folder: Folder()), fake: FixedDisk()) }
    await forAll(calls(disks)).check()
  }
}
