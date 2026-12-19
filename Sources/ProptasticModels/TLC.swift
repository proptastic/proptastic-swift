import Foundation

#if os(macOS) || os(Linux)
  #if canImport(Glibc)
    import Glibc
  #elseif canImport(Darwin)
    import Darwin
  #endif
#endif

/// TLC, run once, as a process of its own (the `tlc` binding, E18): `java -cp <PROPTASTIC_TLC>
/// tlc2.TLC`, `java` from `JAVA_HOME`, else the `PATH`, on modules proptastic wrote into a folder
/// of their own that extend a spec in `library`. One worker, so the same modules print the same,
/// and the folder is deleted after.
package struct TLC: Sendable {
  /// TLC's jar, `tla2tools.jar`.
  package let jar: URL
  /// The `java` that runs it.
  package let java: URL

  /// The modules to write, by name, each one's text, and the config of the one checked, `module`.
  package struct Job {
    let module: String
    let modules: [Written]
    let config: String

    package init(module: String, modules: [Written], config: String) {
      self.module = module
      self.modules = modules
      self.config = config
    }
  }

  /// A file to write, by its name, and its text.
  package struct Written {
    let name: String
    let text: String

    package init(name: String, text: String) {
      self.name = name
      self.text = text
    }
  }

  /// TLC at `jar`, run by `JAVA_HOME`'s `java`, else the one on the `PATH` of `environment`.
  package init(jar: URL, environment: [String: String]) {
    self.jar = jar
    java = Self.java(environment)
  }

  /// The `java` that runs TLC: `JAVA_HOME`'s, else the first on the `PATH`, else `java` itself,
  /// which then can't start.
  package static func java(_ environment: [String: String]) -> URL {
    if let home = environment["JAVA_HOME"], !home.trimmingCharacters(in: .whitespaces).isEmpty {
      return URL(fileURLWithPath: home).appendingPathComponent("bin/java")
    }
    return Executables.onPath("java", environment) ?? URL(fileURLWithPath: "java")
  }

  /// What TLC printed checking `job`, finding the spec in `library`: refused when it couldn't
  /// start, or printed nothing in `limit`.
  package func run(
    _ job: Job, library: URL, limit: Duration,
    under temporary: URL = FileManager.default.temporaryDirectory
  ) throws(TLCFailure) -> String {
    let work = try Work(under: temporary)
    defer { work.remove() }
    for module in job.modules { try work.write(module.name + ".tla", module.text) }
    try work.write(job.module + ".cfg", job.config)
    let arguments = [
      "-XX:+UseParallelGC", Self.temporary(work.folder), "-DTLA-Library=" + library.path, "-cp",
      jar.path, "tlc2.TLC", "-deadlock", "-workers", "1", "-metadir",
      work.folder.appendingPathComponent("states").path, "-config", job.module + ".cfg",
      job.module,
    ]
    let command = Command(executable: java, arguments: arguments, folder: work.folder)
    return try command.printed(into: work.folder.appendingPathComponent("tlc.out"), limit: limit)
      .output
  }

  /// The JVM's temporary folder, `folder`: TLC copies each standard module it reads from its jar,
  /// `TLC.tla` and the rest, into the temporary folder under the module's own name, so two runs
  /// sharing `/tmp` can each read a module the other is writing, cut off.
  static func temporary(_ folder: URL) -> String {
    "-Djava.io.tmpdir=" + folder.path
  }

  /// TLC's first word on what went wrong, or `otherwise`: for a module that doesn't parse, the
  /// first error the parser gave.
  package static func error(_ output: String, otherwise: String) -> String {
    let lines = output.split(separator: "\n", omittingEmptySubsequences: false).map { line in
      line.trimmingCharacters(in: .whitespaces)
    }
    if let errors = lines.firstIndex(where: { line in line.hasPrefix("*** Errors:") }) {
      let said = lines[(errors + 1)...].filter { line in !line.isEmpty }.prefix(2)
      return said.joined(separator: ": ")
    }
    let said = lines.first { line in
      line.hasPrefix("Error") || line.hasPrefix("Unknown") || line.hasPrefix("Attempted")
    }
    return said ?? otherwise
  }
}

/// Why TLC or a tool proptastic runs couldn't say.
package struct TLCFailure: Error, Equatable {
  package let reason: String

  package init(reason: String) {
    self.reason = reason
  }

}

/// A program to run, with its arguments, in a folder.
struct Command {
  let executable: URL
  let arguments: [String]
  let folder: URL

  /// What the program ended with, and what it printed.
  struct Ended {
    /// Its exit code, nil when a signal ended it.
    let code: Int32?
    let output: String
  }

  #if os(macOS) || os(Linux)
    /// How it ended, its output and errors both written into `out`, once it ended; refused when it
    /// couldn't start or ran past `limit`.
    func printed(into out: URL, limit: Duration) throws(TLCFailure) -> Ended {
      let process = Process()
      process.executableURL = executable
      process.arguments = arguments
      process.currentDirectoryURL = folder
      let ended = DispatchSemaphore(value: 0)
      process.terminationHandler = { _ in ended.signal() }
      let descriptor = open(out.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
      guard descriptor != -1 else {
        throw TLCFailure(reason: "couldn't write \(out.path): \(String(cString: strerror(errno)))")
      }
      let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
      defer { try? file.close() }
      do {
        process.standardOutput = file
        process.standardError = file
        process.standardInput = FileHandle.nullDevice
        try process.run()
      } catch {
        throw TLCFailure(reason: "couldn't start \(executable.path): \(error)")
      }
      return try waited(process, ended, out, limit)
    }

    /// `process` waited for, up to `limit`: what it printed into `out`.
    private func waited(
      _ process: Process, _ ended: DispatchSemaphore, _ out: URL, _ limit: Duration
    ) throws(TLCFailure) -> Ended {
      let seconds = Double(limit.components.seconds)
      guard ended.wait(timeout: .now() + seconds) == .success else {
        // Killed, not asked to stop: a child inherits the signals its parent blocks or ignores, and
        // under the tests SIGTERM didn't stop one.
        kill(process.processIdentifier, SIGKILL)
        throw TLCFailure(reason: "nothing in \(limit.components.seconds)s")
      }
      guard let output = try? String(contentsOf: out, encoding: .utf8) else {
        throw TLCFailure(reason: "couldn't read what it printed, \(out.path)")
      }
      let code = process.terminationReason == .exit ? process.terminationStatus : nil
      return Ended(code: code, output: output)
    }
  #else
    /// Refused: proptastic starts no program here, so TLC and Lake run where the tests are
    /// built, on a Mac or Linux.
    func printed(into out: URL, limit: Duration) throws(TLCFailure) -> Ended {
      throw TLCFailure(reason: "couldn't start \(executable.path): \(noProcesses)")
    }
  #endif
}

#if !(os(macOS) || os(Linux))
  /// Why proptastic starts no program here: iOS, tvOS, watchOS and visionOS let an app start
  /// none, and on Android, which could, it has never been run.
  package let noProcesses =
    "proptastic starts other programs only on macOS and Linux, so TLC, Lake, models and crash "
    + "replays don't run here"
#endif

/// A folder of its own for one job, removed once it's done.
struct Work {
  let folder: URL

  /// A new folder under `temporary`, the system's temporary one unless said.
  init(under temporary: URL = FileManager.default.temporaryDirectory) throws(TLCFailure) {
    let name = "proptastic-tlc-\(ProcessInfo.processInfo.processIdentifier)-\(UUID().uuidString)"
    folder = temporary.appendingPathComponent(name)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    } catch {
      throw TLCFailure(reason: "couldn't make \(folder.path): \(error)")
    }
  }

  /// Writes `text` to the file `name` in it.
  func write(_ name: String, _ text: String) throws(TLCFailure) {
    let file = folder.appendingPathComponent(name)
    do {
      try Data(text.utf8).write(to: file)
    } catch {
      throw TLCFailure(reason: "couldn't write \(file.path): \(error)")
    }
  }

  /// Removes it, and all in it.
  func remove() {
    try? FileManager.default.removeItem(at: folder)
  }
}
