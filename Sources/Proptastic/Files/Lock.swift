import Foundation

#if canImport(Glibc)
  import Glibc

#elseif canImport(Android)
  import Android
#elseif canImport(Darwin)
  import Darwin
#endif

/// A lock between processes, and between the tasks of one, on a file every test process shares:
/// the manifest, which SwiftPM's processes and Swift Testing's parallel tests write at once (the
/// `files` binding, E4). It's the system's own lock, `flock`, on a file of its own beside it: each
/// taker opens the file afresh, so two in one process exclude each other as two processes do, and
/// the system lets go of it when its holder ends, killed or not, so no lock outlives its process.
/// Holding it is reading and writing one small file, a few milliseconds.
enum Lock {
  /// Runs `body` holding the lock `file`, waiting while another holds it.
  static func holding<T>(_ file: URL, _ body: () throws(FileError) -> T) throws(FileError) -> T {
    let descriptor = open(file.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o644)
    guard descriptor != -1 else { throw FileError(file, "can't be opened to lock") }
    defer { close(descriptor) }
    guard flock(descriptor, LOCK_EX) == 0 else { throw FileError(file, "can't be locked") }
    defer { flock(descriptor, LOCK_UN) }
    return try body()
  }
}
