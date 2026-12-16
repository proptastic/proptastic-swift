import Foundation
import Testing

/// Runs a try in child processes, one each, and says whether it trapped (S10): a trap ends the
/// process it's in, so the try that crashed a test is replayed, and shrunk, where it can't end the
/// test's own. Counts the children it starts, as the report says how many it took.
final class Children {
  /// The variable that tells a child which try to run: the path of a file holding it, as a running
  /// file writes one. Not a setting: proptastic sets it for its own children.
  static let variable = "PROPTASTIC_TRAP_TRY"
  /// The variable that tells a child started as xcodebuild's test runner which Swift Testing test
  /// to run: a filter, as SwiftPM's `--filter` takes one. Not a setting either.
  static let test = "PROPTASTIC_TRAP_TEST"

  /// Where the property whose tries they run is, `fileID:line`.
  private let at: String
  private let launch: (Running) -> Fault?
  /// How many children it has started.
  private(set) var started = 0
  /// Whether a child ran past its time and was stopped: none is started after it, as the next
  /// would likely be stuck as well.
  private var stopped = false

  /// Children that run tries of the property at `at`, each started by `launch`, which runs a try
  /// in one and says how it trapped, or nil when it didn't.
  init(at: String, launch: @escaping (Running) -> Fault?) {
    self.at = at
    self.launch = launch
  }

  /// How `trying` trapped in a child of its own; nil when it didn't, or when a child before it
  /// was stopped, as none is started then. A child that's stopped says so as its fault, so the
  /// crash is reported with why it wasn't replayed.
  func trapped(_ trying: Trying) -> Fault? {
    guard !stopped else { return nil }
    started += 1
    let fault = launch(Running(at: at, trying: trying))
    stopped = fault?.kind == Child.overTime
    return fault
  }
}

/// The fault a child that died of `signal` says, from what it wrote to its standard error: the
/// runtime's last line naming a fatal error and where, `Swift/Array.swift:7: Fatal error: Index
/// out of range`, the place being where it trapped; else, or when it isn't text, the signal, as
/// the place too.
func trapped(said: Data, signal: Int32) -> Fault {
  let markers = [": Fatal error", ": Precondition failed", ": Assertion failed"]
  let text = String(bytes: said, encoding: .utf8) ?? ""
  for logged in text.lines.reversed() {
    let line = unlogged(String(logged))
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

/// `line` without the date, time and process a line of Apple's system log leads with,
/// `2026-12-14 21:10:48.405598-0600 xctest[66289:467884464] `, as the runtime's fatal line has
/// beside its own when a test runs in xcodebuild's test runner: else as it is. Each child's line
/// would otherwise name a place of its own, and no shrunk input would trap at the same place.
func unlogged(_ line: String) -> String {
  let logged = #/^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+[-+]\d{4} [^\[\]]+\[\d+:\d+\] /#
  guard let prefix = line.firstMatch(of: logged) else { return line }
  return String(line[prefix.range.upperBound...])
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
      let launch = Launch(
        environment: ProcessInfo.processInfo.environment, arguments: CommandLine.arguments)
      let replaying = Child(replaying: String(describing: test.id), from: file, launched: launch)
      return replaying.map { child in
        Children(at: kept.at) { running in
          try? Store.replace(file, with: running.text)
          return child.trapped()
        }
      }
    }
  }

  /// A child process: what it runs, with what, and for how long at most.
  struct Child {
    let executable: URL
    let arguments: [String]
    let environment: [String: String]
    /// How long it may run, in seconds, before it's stopped: a child runs one try, and one that
    /// runs this long is taken as stuck, as a child waiting for something that never comes is.
    var limit: TimeInterval = 120

    /// The place a child stopped for running past its limit is said to have trapped at.
    static let overTime = Fault.Kind.trapped(at: "a child process past its time")

    /// How it looks at whether it has ended: the system's own look, but in tests.
    var look: (pid_t) -> ChildEnd? = ChildEnd.of

    /// Runs it to its end, or to its limit: how it trapped, from its standard error; that it was
    /// stopped, when it ran past its limit; or nil when it ended otherwise or couldn't start. Its
    /// end is looked for, not waited on through Foundation, which may hear of it late or never;
    /// Foundation is asked how it ended only when it has reaped the child before it was seen.
    func trapped() -> Fault? {
      let errors = Pipe()
      let process = prepared(erring: errors)
      let heard = DispatchSemaphore(value: 0)
      process.terminationHandler = { _ in heard.signal() }
      guard (try? process.run()) != nil else { return nil }
      let said = ErrorsRead(errors.fileHandleForReading)
      let pid = process.processIdentifier
      let deadline = DispatchTime.now() + limit
      let asHeard = {
        heard.wait(timeout: deadline) == .success
          ? ChildEnd(heard: process.terminationReason, status: process.terminationStatus) : nil
      }
      guard let end = ChildEnd.awaited(pid, for: limit, looking: look)?.known(else: asHeard),
        let text = said.all(by: deadline)
      else {
        // Foundation starts a child as the leader of a process group of its own, so the group is
        // stopped with it, and nothing it started holds its standard error open. Foundation
        // reaps it; nothing here waits.
        kill(-pid, SIGKILL)
        return stopped()
      }
      guard case .signalled(let signal) = end else { return nil }
      return Proptastic.trapped(said: text, signal: signal)
    }

    /// The process it runs in, not yet run, its standard error written to `errors`.
    private func prepared(erring errors: Pipe) -> Process {
      let process = Process()
      process.executableURL = executable
      process.arguments = arguments
      process.environment = environment
      process.standardOutput = FileHandle.nullDevice
      process.standardError = errors
      return process
    }

    /// What a child stopped at its limit says: that it was, and what it ran.
    func stopped() -> Fault {
      let message =
        "proptastic: a child process replaying the crash ran \(grouped(Int(limit))) seconds "
        + "without ending, so it was stopped and the crash isn't shrunk: "
        + ([executable.path] + arguments).joined(separator: " ")
      return Fault(message: message, kind: Self.overTime)
    }
  }

  extension Child {
    /// A child that runs the test `id` alone, its try read from `file`, as `launch` says this
    /// process was started, with Swift's backtracer off so a child that traps ends at once.
    /// Under SwiftPM, the test binary or the tool that loads it, started again with a filter.
    /// Under `xcodebuild`, its test runner with the test bundle alone, as a runner started so takes
    /// none of xcodebuild's options, and without the variables that join xcodebuild's session, as
    /// a runner that has them waits for xcodebuild to say what to run, and xcodebuild never does:
    /// the filter goes in `Children.test`, for proptastic to run the test as the bundle loads
    /// (`ReplayingAlone`). None when `launch` names no program.
    init?(replaying id: String, from file: URL, launched launch: Launch) {
      guard let program = launch.arguments.first else { return nil }
      var environment = launch.environment
      environment[Children.variable] = file.path
      environment["SWIFT_BACKTRACE"] = "enable=no"
      let executable = URL(fileURLWithPath: program)
      let given = Array(launch.arguments.dropFirst())
      guard Rerun.host(of: launch, commands: nil) == .xcodebuild,
        let bundle = launch.environment["XCTestBundlePath"]
      else {
        self.init(
          executable: executable, arguments: childArguments(given, id: id),
          environment: environment)
        return
      }
      environment = environment.filter { variable, _ in !variable.hasPrefix("XCTest") }
      environment[Children.test] = "^" + escapedForRegex(id) + "$"
      self.init(executable: executable, arguments: [bundle], environment: environment)
    }
  }

  /// What a child writes to its standard error, read to its end on a thread of its own, as a
  /// child may write more than a pipe holds before it ends.
  final class ErrorsRead: @unchecked Sendable {
    private let lock = NSLock()
    private var read: Data?
    private let done = DispatchSemaphore(value: 0)

    init(_ handle: FileHandle) {
      Thread.detachNewThread { [self] in
        let data = handle.readDataToEndOfFile()
        lock.withLock { read = data }
        done.signal()
      }
    }

    /// All it wrote, once it has closed its standard error, waiting until `deadline` at most;
    /// nil when it hasn't by then.
    func all(by deadline: DispatchTime) -> Data? {
      guard done.wait(timeout: deadline) == .success else { return nil }
      return lock.withLock { read }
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
