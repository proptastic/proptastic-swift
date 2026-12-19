import Foundation
import ProptasticModels

#if os(macOS) || os(Linux)
  #if canImport(Glibc)
    import Glibc
  #elseif canImport(Darwin)
    import Darwin
  #endif

  /// A model's own process: its standard input and output, a line at a time. Its standard error is
  /// the test's, so what a model says there is seen.
  final class ModelProcess: ModelLines {
    private let process: Process
    private let input: FileHandle
    private let output: FileHandle
    /// What the model has written past the last line read.
    private var unread: [UInt8] = []
    /// Whether the model's output has ended: it can answer nothing more, so it has stopped,
    /// though its process may not have ended yet.
    private var silent = false
    /// The model as it was started: its program and arguments.
    private let command: String
    /// How long, in seconds, a model may take to end once it's stopped, before it's killed.
    var limit: TimeInterval = 10

    /// `executable`, a file, started with `arguments` in `folder`; or why it couldn't be.
    init(_ executable: URL, _ arguments: [String], in folder: URL) throws {
      // A model that stops before reading its line would end the test with SIGPIPE: the write
      // fails instead, and the model is said to have stopped.
      signal(SIGPIPE, SIG_IGN)
      command = ([executable.path] + arguments).joined(separator: " ")
      process = Process()
      process.executableURL = executable
      process.arguments = arguments
      process.currentDirectoryURL = folder
      let toModel = Pipe()
      let fromModel = Pipe()
      process.standardInput = toModel
      process.standardOutput = fromModel
      input = toModel.fileHandleForWriting
      output = fromModel.fileHandleForReading
      try process.run()
      // The model's end of its output is its own: held here too, its output would never be seen to
      // end. Foundation closes the model's end of its input itself.
      try? fromModel.fileHandleForWriting.close()
    }

    func send(_ line: String) throws(ModelFailure) {
      // A write races the process's end once its output has: refused at once, the same each run.
      guard !silent else { throw ModelFailure(description: "its output ended") }
      do {
        try input.write(contentsOf: Array((line + "\n").utf8))
      } catch {
        throw ModelFailure(description: String(describing: error))
      }
    }

    func receive() -> String? {
      while !unread.contains(UInt8(ascii: "\n")) {
        let read = output.availableData
        guard !read.isEmpty else {
          silent = true
          return unread.isEmpty ? nil : taken()
        }
        unread += read
      }
      return taken()
    }

    /// The line at the start of what's unread, taken from it with its line break: its text, a
    /// return before the break left out, and a line that isn't UTF-8 read as none.
    private func taken() -> String {
      let line = unread.prefix { byte in byte != UInt8(ascii: "\n") }
      unread.removeFirst(min(line.count + 1, unread.count))
      let trimmed = line.last == UInt8(ascii: "\r") ? line.dropLast() : line
      return String(bytes: trimmed, encoding: .utf8) ?? ""
    }

    /// Whether the model's process has ended, whether or not Foundation has heard it has.
    var ended: Bool { ChildEnd.seen(process.processIdentifier) }

    /// Ends the model's input, so a model reading its lines to the end stops, then stops it, and
    /// waits for it to end, `limit` at most: past that, it's killed, and what's returned says so.
    /// Its end is looked for, not waited on through Foundation, which may never hear of it while
    /// dispatch is short of threads.
    @discardableResult
    func close() -> String? {
      try? input.close()
      // Foundation's own `terminate` signals a process only while it runs.
      process.terminate()
      let pid = process.processIdentifier
      guard ChildEnd.awaited(pid, for: limit) == nil else { return nil }
      // Foundation starts a child as the leader of a process group of its own, so what the model
      // started is killed with it, and nothing it started holds its output open.
      kill(-pid, SIGKILL)
      return "proptastic: the model \(command) didn't end within \(grouped(Int(limit))) seconds of "
        + "being stopped, so it was killed"
    }
  }
#endif

extension Model {
  /// The model started, in the package's root `root`, `models` being where a model named without
  /// a path is: its first line read. Or why it couldn't be, ending in how to build it.
  func started(in root: URL, models: URL) throws(ModelFailure) -> ModelSession {
    switch program {
    case .command(let executable, let arguments):
      let lines = try Self.spawned(executable, arguments, in: root, building: nil)
      return try ModelSession(kind: "command", over: lines)
    case .lean(let project, let executable, let name):
      let built = project.map { project in Self.path(project, from: root) }
      let place = (built ?? models.appendingPathComponent("lean")).standardizedFileURL
      let program = place.appendingPathComponent(".lake/build/bin/" + executable).path
      let lines: any ModelLines
      do throws(ModelFailure) {
        lines = try Self.spawned(program, [], in: root, building: place)
      } catch {
        var unstarted = error
        unstarted.unstarted = UnstartedLean(name: name, program: program, project: place.path)
        throw unstarted
      }
      let session = try ModelSession(kind: "Lean", over: lines)
      session.version = session.version ?? LakeVersion.of(place)
      return session
    }
  }

  #if os(macOS) || os(Linux)
    /// `executable` run with `arguments` in `root`, or why it couldn't be, saying how to build the
    /// Lake project `building` when it's a Lean model's.
    private static func spawned(
      _ executable: String, _ arguments: [String], in root: URL, building: URL?
    ) throws(ModelFailure) -> any ModelLines {
      do {
        let file = try found(executable, in: root)
        return try ModelProcess.started(file, arguments, in: root)
      } catch {
        let how = building.map { project in ": run `lake build` in \(project.path)" } ?? ""
        let words = ([executable] + arguments).joined(separator: " ")
        throw ModelFailure(
          description: "proptastic: couldn't start the model \(words) (\(error))\(how)")
      }
    }
  #else
    /// Refused: proptastic starts no program here.
    private static func spawned(
      _ executable: String, _ arguments: [String], in root: URL, building: URL?
    ) throws(ModelFailure) -> any ModelLines {
      let words = ([executable] + arguments).joined(separator: " ")
      throw ModelFailure(
        description: "proptastic: couldn't start the model \(words): \(noProcesses)")
    }
  #endif

  /// The file `executable` names: a path from `root`, or, with no `/` in it, the first executable
  /// file of that name on the `PATH`.
  static func found(
    _ executable: String, in root: URL,
    environment: [String: String] = ProcessInfo.processInfo.environment
  ) throws -> URL {
    guard !executable.contains("/") else {
      let file = Self.path(executable, from: root).standardizedFileURL
      guard FileManager.default.isExecutableFile(atPath: file.path) else {
        throw ModelFailure(description: "no such program")
      }
      return file
    }
    guard let file = Executables.onPath(executable, environment) else {
      throw ModelFailure(description: "no \(executable) on the PATH")
    }
    return file
  }

  /// `path` taken from the folder `root` when it's relative; as it is when it starts with `/`.
  static func path(_ path: String, from root: URL) -> URL {
    PackageRoot.path(path, from: root)
  }
}
