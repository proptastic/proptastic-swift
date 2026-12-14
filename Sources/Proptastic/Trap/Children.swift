import Foundation
import Testing

/// Runs a try in child processes, one each, and says whether it trapped (S10): a trap ends the
/// process it's in, so the try that crashed a test is replayed, and shrunk, where it can't end the
/// test's own. Counts the children it starts, as the report says how many it took.
final class Children {
  /// The variable that tells a child which try to run: the path of a file holding it, as a running
  /// file writes one. Not a setting: proptastic sets it for its own children.
  static let variable = "PROPTASTIC_TRAP_TRY"

  /// Where the property whose tries they run is, `fileID:line`.
  private let at: String
  private let launch: (Running) -> Fault?
  /// How many children it has started.
  private(set) var started = 0

  /// Children that run tries of the property at `at`, each started by `launch`, which runs a try
  /// in one and says how it trapped, or nil when it didn't.
  init(at: String, launch: @escaping (Running) -> Fault?) {
    self.at = at
    self.launch = launch
  }

  /// How `trying` trapped in a child of its own; nil when it didn't.
  func trapped(_ trying: Trying) -> Fault? {
    started += 1
    return launch(Running(at: at, trying: trying))
  }
}

/// The fault a child that died of `signal` says, from what it wrote to its standard error: the
/// runtime's last line naming a fatal error and where, `Swift/Array.swift:7: Fatal error: Index
/// out of range`, the place being where it trapped; else, or when it isn't text, the signal, as
/// the place too.
func trapped(said: Data, signal: Int32) -> Fault {
  let markers = [": Fatal error", ": Precondition failed", ": Assertion failed"]
  let text = String(bytes: said, encoding: .utf8) ?? ""
  for line in text.lines.reversed() {
    for marker in markers {
      if let found = line.range(of: marker) {
        let place = String(line[..<found.lowerBound])
        return Fault(message: String(line), kind: .trapped(at: place))
      }
    }
  }
  let name = signalNames[signal] ?? "signal \(signal)"
  return Fault(message: "crashed with \(name)", kind: .trapped(at: name))
}

/// The signals a trap ends a process with, by their names.
let signalNames = [
  SIGILL: "SIGILL", SIGTRAP: "SIGTRAP", SIGABRT: "SIGABRT", SIGSEGV: "SIGSEGV", SIGBUS: "SIGBUS",
]

/// The options of the test binary's own command line that a child doesn't take on: those that
/// pick tests, and those that write where the parent's run writes, its event stream among them,
/// which a tool such as mutastic reads.
let parentsOwn: Set<String> = [
  "--filter", "--skip", "--event-stream-output-path", "--event-stream-version",
  "--experimental-event-stream-version", "--xunit-output", "--attachments-path",
  "--experimental-attachments-path", "--configuration-path", "--repetitions", "--repeat-until",
]

/// The arguments a child is started with: the parent's own, as the test binary or the tool that
/// loads it was started, without the options `parentsOwn` names and their values, then a filter
/// that picks the one test whose id is `id`, as a regular expression anchored at both ends.
func childArguments(_ given: [String], id: String) -> [String] {
  var kept: [String] = []
  var skipping = false
  for argument in given {
    let option = String(argument.prefix { $0 != "=" })
    if skipping {
      skipping = false
    } else if parentsOwn.contains(option) {
      skipping = option == argument
    } else {
      kept.append(argument)
    }
  }
  return kept + ["--filter", "^" + escapedForRegex(id) + "$"]
}

/// `text` with each character a regular expression reads as more than itself escaped.
func escapedForRegex(_ text: String) -> String {
  let special = Set("\\^$.|?*+()[]{}")
  return text.reduce(into: "") { escaped, character in
    if special.contains(character) { escaped.append("\\") }
    escaped.append(character)
  }
}

#if os(macOS) || os(Linux)
  /// What a crash's line says of its next run, where it can replay the crash in child processes.
  let nextRun = "its next run replays the crashing try in child processes and shrinks it"

  extension Children {
    /// Children that are each the test binary, started as this process was, run for `test`
    /// alone, to replay the tries of the property whose files are `kept`: the try written to its
    /// `child` file, whose path `variable` gives, and Swift's backtracer off, so a child that
    /// traps ends at once. None in a child itself, as `environment` says: a child never starts
    /// another, so however a child goes wrong, a replay is one process deep.
    static func replaying(_ test: Test, _ kept: Kept, _ environment: [String: String])
      -> Children?
    {
      guard environment[variable] == nil else { return nil }
      let file = kept.child
      let arguments = CommandLine.arguments
      let id = String(describing: test.id)
      var environment = ProcessInfo.processInfo.environment
      environment[Self.variable] = file.path
      environment["SWIFT_BACKTRACE"] = "enable=no"
      let child = Child(
        executable: URL(fileURLWithPath: arguments[0]),
        arguments: childArguments(Array(arguments.dropFirst()), id: id), environment: environment)
      return Children(at: kept.at) { running in
        try? Store.replace(file, with: running.text)
        return child.trapped()
      }
    }
  }

  /// A child process: what it runs, with what.
  struct Child {
    let executable: URL
    let arguments: [String]
    let environment: [String: String]

    /// Runs it to its end: how it trapped, from its standard error, or nil when it ended
    /// otherwise or couldn't start.
    func trapped() -> Fault? {
      let process = Process()
      process.executableURL = executable
      process.arguments = arguments
      process.environment = environment
      let errors = Pipe()
      process.standardOutput = FileHandle.nullDevice
      process.standardError = errors
      guard (try? process.run()) != nil else { return nil }
      let said = errors.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      guard process.terminationReason == .uncaughtSignal else { return nil }
      return Proptastic.trapped(said: said, signal: process.terminationStatus)
    }
  }
#else
  /// What a crash's line says of its next run, where no child process can be started to replay it.
  let nextRun = "it can't be replayed in a child process here, so it isn't shrunk"

  extension Children {
    /// None: no child process can be started here.
    static func replaying(_ test: Test, _ kept: Kept, _ environment: [String: String])
      -> Children?
    { nil }
  }
#endif
