import Synchronization

#if canImport(Glibc)
  import Glibc

#elseif canImport(Android)
  import Android
#elseif canImport(Darwin)
  import Darwin
#endif

extension Search {
  /// Where a search's answers go, and whether it's been told to stop: protocol 1's answers to a
  /// search (decision 70), one line each, its fields separated by tabs.
  protocol Answers: AnyObject, Sendable {
    /// One answer: its fields, a tab between each.
    func say(_ fields: [String])
    /// Whether the search has been told to stop.
    var stopping: Bool { get }
  }

  /// The process's stdout, and a `STOP` line on its stdin, read as it comes without waiting for
  /// one: written straight to the file, the answers are never captured with a test's own output.
  final class Stdio: Answers {
    /// The file answers are written to.
    private let output: Int32
    /// The file a `STOP` line is read from.
    private let input: Int32
    /// What's been read of the input, and whether an answer has been said.
    private let state = Mutex(StdinRead())

    init(output: Int32 = STDOUT_FILENO, input: Int32 = STDIN_FILENO) {
      self.output = output
      self.input = input
    }

    func say(_ fields: [String]) {
      let first = state.withLock { read in
        defer { read.said = true }
        return !read.said
      }
      let line = Array(((first ? "\n" : "") + fields.joined(separator: "\t") + "\n").utf8)
      line.withUnsafeBytes { bytes in _ = write(output, bytes.baseAddress, bytes.count) }
    }

    /// Whether a `STOP` line has come: what's waiting on the input is read, never waited for.
    var stopping: Bool {
      state.withLock { read in
        while !read.ended && Self.waiting(input) {
          read.take(from: input)
        }
        return read.stopped
      }
    }

    /// Whether `file` has something to read now, or has ended.
    static func waiting(_ file: Int32) -> Bool {
      var polled = pollfd(fd: file, events: Int16(POLLIN), revents: 0)
      return poll(&polled, 1, 0) > 0
    }
  }
}

/// What a search's stdio has read of its input: what's waiting for a line's end, whether the
/// input has ended, and whether a `STOP` line came; and whether an answer has been said, as the
/// first starts on a line of its own, the test runner having perhaps left one unended.
private struct StdinRead {
  var pending: [UInt8] = []
  var ended = false
  var stopped = false
  var said = false
}

extension StdinRead {
  /// Reads what `file` has, and whether a whole line of it says `STOP`; at its end, or an error,
  /// it has ended.
  mutating func take(from file: Int32) {
    var bytes = [UInt8](repeating: 0, count: 512)
    let count = bytes.withUnsafeMutableBytes { read(file, $0.baseAddress, $0.count) }
    guard count > 0 else {
      ended = true
      return
    }
    pending += bytes.prefix(count)
    while let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
      let isSpace = { (byte: UInt8) in byte == 0x20 || byte == 0x09 || byte == 0x0D }
      let line = pending[..<end].drop(while: isSpace).reversed().drop(while: isSpace)
      pending.removeSubrange(...end)
      if Array(line.reversed()) == Array("STOP".utf8) { stopped = true }
    }
  }
}
