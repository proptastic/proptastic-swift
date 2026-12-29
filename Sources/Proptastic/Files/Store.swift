import Foundation
import Synchronization

#if canImport(Glibc)
  import Glibc

#elseif canImport(Android)
  import Android
#elseif canImport(Darwin)
  import Darwin
#endif

/// A file that's there but can't be read or written as it should be: what's wrong, and where. A
/// property never fails for one: its failure already says all a person needs, and the files are a
/// tool's convenience.
struct FileError: Error, Equatable, CustomStringConvertible {
  /// The file's path.
  let file: String
  /// What's wrong with it, in a person's words.
  let problem: String

  init(_ file: URL, _ problem: String) {
    self.file = file.path
    self.problem = problem
  }

  /// `path: problem`.
  var description: String { "\(file): \(problem)" }
}

/// Reading and writing the files whole, the one way every store does.
enum Store {
  /// How many files this process has written, which names each one's temporary file.
  private static let writes = Atomic<Int>(0)

  /// The text of `file`, or nil when there's no such file: one that's there and can't be read as
  /// UTF-8 text, a directory among them, is an error.
  static func read(_ file: URL) throws(FileError) -> String? {
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    do {
      return try String(contentsOf: file, encoding: .utf8)
    } catch {
      throw FileError(file, "can't be read as text")
    }
  }

  /// Writes `text` to `file`, the folders above it made first: to a temporary file beside it,
  /// then moved over it, so a reader, in this process or another, sees the old file or the new
  /// one, never half of one. The temporary file's name ends `.tmp`, which no reader reads. It's
  /// written without Foundation, which has the disk take each file before it returns: a crash of
  /// the machine may lose the newest of these, and every property would wait for the disk.
  static func replace(_ file: URL, with text: String) throws(FileError) {
    let folder = file.deletingLastPathComponent()
    try Folder.make(folder)
    let count = writes.add(1, ordering: .relaxed).oldValue
    let temporary = folder.appendingPathComponent(
      ".\(file.lastPathComponent).\(getpid()).\(count).tmp")
    guard put(text, in: temporary.path, O_TRUNC) else {
      try? FileManager.default.removeItem(at: temporary)
      throw FileError(file, "can't be written")
    }
    guard rename(temporary.path, file.path) == 0 else {
      try? FileManager.default.removeItem(at: temporary)
      throw FileError(file, "can't be moved into place")
    }
  }

  /// Appends `text` to the file at `path`, made if it isn't there, in one write, so processes
  /// appending at once never interleave their lines. Whether it was all written.
  @discardableResult
  static func append(_ text: String, to path: String) -> Bool {
    put(text, in: path, O_APPEND)
  }

  /// Writes `text` in one write to the file at `path`, made if it isn't there and opened with
  /// `how` as well. Whether it was all written.
  private static func put(_ text: String, in path: String, _ how: Int32) -> Bool {
    let descriptor = open(path, O_WRONLY | O_CREAT | O_CLOEXEC | how, 0o644)
    guard descriptor != -1 else { return false }
    defer { close(descriptor) }
    let bytes = Array(text.utf8)
    return bytes.withUnsafeBytes { buffer in
      write(descriptor, buffer.baseAddress, buffer.count) == buffer.count
    }
  }

  /// Deletes `file`; none there is no error.
  static func delete(_ file: URL) throws(FileError) {
    guard unlink(file.path) == 0 || errno == ENOENT else {
      throw FileError(file, "can't be deleted")
    }
  }

  /// The files directly in `folder` whose names end `.txt`, in order of their names; none when
  /// there's no such folder.
  static func texts(in folder: URL) -> [URL] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return names.filter { $0.hasSuffix(".txt") }.sorted().map(folder.appendingPathComponent)
  }
}

extension String {
  /// The text's lines, each ended by a line feed, or a carriage return and a line feed, which
  /// Swift reads as one character, or by the text's end.
  var lines: [Substring] {
    split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }
  }
}
