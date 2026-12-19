import Foundation

#if os(macOS) || os(Linux)
  #if canImport(Glibc)
    import Glibc
  #elseif canImport(Darwin)
    import Darwin
  #endif

  extension ModelProcess {
    /// How many times a model is started while its program is busy, and how long between: a second
    /// in all, as a loaded machine can take that long to let a program go.
    static let busyTries = 50
    static let busyPause = 0.02

    /// The model `executable`, started with `arguments` in `folder`, tried again, 20 ms apart, up
    /// to 50 times, while the system says its program is busy (`Text file busy`). A model is a
    /// program proptastic may run as soon as it's written or built, and for an instant after
    /// another thread starts a process, that process holds a copy of every descriptor this one has
    /// open, a program being written among them, until it runs its own.
    static func started(_ executable: URL, _ arguments: [String], in folder: URL) throws
      -> ModelProcess
    {
      for _ in 1..<busyTries {
        do {
          return try ModelProcess(executable, arguments, in: folder)
        } catch let error where busy(error) {
          Thread.sleep(forTimeInterval: busyPause)
        }
      }
      return try ModelProcess(executable, arguments, in: folder)
    }
  }

  /// Whether `error`, from starting a process, says its program is busy, open for writing: itself,
  /// or the error beneath it, as Foundation wraps the system's.
  func busy(_ error: any Error) -> Bool {
    let error = error as NSError
    if error.domain == NSPOSIXErrorDomain && error.code == Int(ETXTBSY) { return true }
    return (error.userInfo[NSUnderlyingErrorKey] as? NSError).map(busy) ?? false
  }
#endif
