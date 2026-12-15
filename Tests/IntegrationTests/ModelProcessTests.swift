import Foundation
import Testing

@testable import Proptastic

/// A model in `sh`, written into `folder` as `name`: it greets with `hello`, then answers each line
/// `[n]` with `{"outcome": "even" or "odd", "answer": 2n}`, and stops at a line `stop`.
private func doubling(_ name: String, in folder: URL, hello: String) throws -> URL {
  let file = folder.appendingPathComponent(name)
  let script = """
    #!/bin/sh
    echo '\(hello)'
    while read -r line; do
      [ "$line" = stop ] && exit 0
      n=${line#[}; n=${n%]}
      if [ $((n % 2)) -eq 0 ]; then kind=even; else kind=odd; fi
      echo "{\\"outcome\\":\\"$kind\\",\\"answer\\":$((n * 2))}"
    done
    """
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try executable(Data(script.utf8), at: file)
  return file
}

/// Writes `bytes` into a new executable file at `file`, its descriptor closed on another process's
/// exec: tests run at once start processes from other threads, and a child that held the file
/// open for writing would make starting it fail as `Text file busy`.
private func executable(_ bytes: Data, at file: URL) throws {
  let descriptor = open(file.path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o755)
  guard descriptor != -1 else { throw CocoaError(.fileWriteUnknown) }
  let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
  try handle.write(contentsOf: bytes)
  try handle.close()
}

/// An executable `sh` script in `folder` named `name`, its lines `body`.
private func script(_ name: String, in folder: URL, _ body: String) throws -> URL {
  let file = folder.appendingPathComponent(name)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try executable(Data(("#!/bin/sh\n" + body + "\n").utf8), at: file)
  return file
}

private let doublingHello = #"{"model":"Doubling","outcomes":[{"name":"even"},{"name":"odd"}]}"#

/// A digit, one choice up to 9.
private struct Digit: Domain {
  func draw(_ source: Source) -> UInt64 { source.choice(9) }
}

/// What following `model`, started in `root`, reported and told, the code answering `answer`.
private func followed(
  _ model: Model, in root: URL, _ answer: @escaping (UInt64) -> UInt64
) async -> [String] {
  let said = Said()
  let reporting = Reporting(say: { text in said.add(text) }, tell: { line in said.add(line) })
  await forAll(Digit()).seed(0x5eed).tries(20).follows(
    reporting: reporting,
    starting: { _ throws(ModelFailure) in
      try model.started(in: root, models: root.appendingPathComponent("models"))
    }, answer)
  return said.all
}

/// What was reported, kept across tries.
private final class Said: @unchecked Sendable {
  private let lock = NSLock()
  private var kept: [String] = []
  func add(_ text: String) { lock.withLock { kept.append(text) } }
  var all: [String] { lock.withLock { kept } }
}

/// An `sh` script that ends at once, leaving behind a process of its own that runs while `flag`
/// is there, 20 seconds at most, and ignores SIGTERM, as stopping a model sends it: what it holds
/// open of its parent's, as Foundation's way of hearing of its parent's end on Linux, stays open
/// as long.
private func leavingBehind(_ flag: URL) -> String {
  """
  trap '' TERM
  touch "\(flag.path)"
  i=0
  while [ -e "\(flag.path)" ] && [ $i -lt 200 ]; do sleep 0.1; i=$((i + 1)); done \
    < /dev/null > /dev/null 2>&1 &
  """
}

/// Whether Foundation hears within `seconds` that a process it started, `script` in `sh`, has
/// ended, once its end is seen without Foundation.
private func foundationHears(_ script: String, within seconds: TimeInterval) throws -> Bool {
  let probe = Process()
  probe.executableURL = URL(fileURLWithPath: "/bin/sh")
  probe.arguments = ["-c", script]
  try probe.run()
  try #require(ChildEnd.awaited(probe.processIdentifier, for: 10))
  let deadline = Date(timeIntervalSinceNow: seconds)
  while probe.isRunning && Date() < deadline { usleep(10_000) }
  return !probe.isRunning
}

/// The integration tier: each test starts a model, a process of its own.
@Suite struct ModelProcessTests {
  @Test func aCommandModelIsFollowedFromThePackagesRoot() async throws {
    let root = scratch()
    _ = try doubling("double.sh", in: root.appendingPathComponent("models"), hello: doublingHello)
    let said = await followed(command("sh", "models/double.sh"), in: root) { digit in digit * 2 }
    let claim = try #require(said.first)
    // The model's claim, then the pass's own line, as any pass over few values has (decision 47).
    #expect(said.count == 2)
    #expect(
      said.last?.hasSuffix(
        " passed 20 tries · this draws 10 values: .exhaustively() checks them all") == true)
    #expect(claim.hasPrefix("followed model Doubling on 20 tries (command) · outcomes even "))
  }

  /// The public word, from a file in no package: what the property keeps goes to the temporary
  /// folder, and a pass records nothing.
  @Test func followsRunsTheModelOnEveryTry() async throws {
    let folder = scratch()
    let model = try doubling("double.sh", in: folder, hello: doublingHello)
    let logged = folder.appendingPathComponent("lines")
    // `end` once the model has stopped, whether its input ended or it was stopped.
    let logging = try script(
      "logged.sh", in: folder,
      """
      log="\(logged.path)"
      trap 'echo end >> "$log"; trap - EXIT; exit' TERM
      trap 'echo end >> "$log"' EXIT
      tee "$log" | sh "\(model.path)"
      """)
    let outside = "/proptastic-tests/outside-any-package/Tests.swift"
    let digits = forAll(Digit(), filePath: outside).seed(0x5eed).tries(20)
    await digits.follows(command(logging.path)) { digit in digit * 2 }
    let lines = (try String(contentsOf: logged, encoding: .utf8)).split(separator: "\n")
    #expect(lines.count == 21)
    #expect(lines.last == "end")
    await withKnownIssue {
      await digits.follows(command("./no-model")) { digit in digit * 2 }
    }
  }

  @Test func aLeanModelIsTheProgramLakeBuiltVersionedByItsPackage() async throws {
    let root = scratch()
    let project = root.appendingPathComponent("models/lean")
    let bin = project.appendingPathComponent(".lake/build/bin")
    _ = try doubling("doubling", in: bin, hello: doublingHello)
    try Data("version = \"0.3.0\"\n".utf8).write(
      to: project.appendingPathComponent("lakefile.toml"))
    let said = await followed(lean("Doubling"), in: root) { digit in digit + digit }
    #expect(try #require(said.first).hasPrefix("followed model Doubling 0.3.0 on 20 tries (Lean)"))
    let failed = await followed(lean("models/lean", "doubling"), in: root) { digit in digit }
    #expect(
      try #require(failed.first).hasPrefix(
        "does not follow model Doubling 0.3.0 (Lean)\nmodel Doubling said 2, code said 1 (outcome "
          + "odd)\n"))
  }

  @Test func aLeanModelThatIsntBuiltSaysHowToBuildIt() async throws {
    let root = scratch()
    let said = await followed(lean("Desk"), in: root) { digit in digit }
    let project = root.appendingPathComponent("models/lean").standardizedFileURL.path
    #expect(
      said == [
        "proptastic: couldn't start the model \(project)/.lake/build/bin/desk (no such program): "
          + "run `lake build` in \(project)"
      ])
  }

  @Test func aCommandThatCantStartSaysWhy() async throws {
    let said = await followed(command("./no-model", "--quick"), in: scratch()) { digit in digit }
    #expect(said == ["proptastic: couldn't start the model ./no-model --quick (no such program)"])
  }

  @Test func aModelThatStopsIsSaidToHaveStopped() throws {
    let folder = scratch()
    let script = try doubling("double.sh", in: folder, hello: doublingHello)
    let process = try ModelProcess.started(script, [], in: folder)
    #expect(process.receive() == doublingHello)
    try process.send("[3]")
    #expect(process.receive() == #"{"outcome":"odd","answer":6}"#)
    try process.send("stop")
    #expect(process.receive() == nil)
    #expect(throws: ModelFailure.self) { try process.send("[1]") }
    process.close()
  }

  @Test func aModelThatClosedItsInputRefusesALine() throws {
    let folder = scratch()
    // Its input closed before it says hello, so once the hello is read, none reads the pipe,
    // whether or not its process has ended yet.
    let deaf = try script("deaf.sh", in: folder, "exec 0<&-; echo hello")
    let process = try ModelProcess.started(deaf, [], in: folder)
    #expect(process.receive() == "hello")
    // A process another test starts at that moment holds a copy of the pipe until it runs its own
    // program, so a write may still go through then: the write is refused by the last try.
    let refused = (0..<10).contains { _ in
      do {
        try process.send("[1]")
        Thread.sleep(forTimeInterval: 0.01)
        return false
      } catch {
        return error is ModelFailure
      }
    }
    #expect(refused)
    process.close()
  }

  @Test func aModelWhoseProgramIsBusyIsStartedOnceItsFree() throws {
    let folder = scratch()
    let model = try script("busy.sh", in: folder, "echo hello")
    let writing = try FileHandle(forWritingTo: model)
    // Let go on a thread of its own: a queue of the shared pool may be busy for longer than the
    // retries last on a loaded machine. Linux alone proves the retry: Darwin runs a program open
    // for writing, so there this passes on the first try.
    Thread.detachNewThread {
      Thread.sleep(forTimeInterval: 0.06)
      try? writing.close()
    }
    let process = try ModelProcess.started(model, [], in: folder)
    #expect(process.receive() == "hello")
    process.close()
  }

  // Linux refuses to run a program open for writing; Darwin runs it, so there it's never busy.
  #if os(Linux)
    @Test func aModelWhoseProgramStaysBusyIsntStarted() throws {
      let folder = scratch()
      let model = try script("held.sh", in: folder, "echo hello")
      let writing = try FileHandle(forWritingTo: model)
      defer { try? writing.close() }
      #expect { try ModelProcess.started(model, [], in: folder) } throws: { error in busy(error) }
    }
  #endif

  @Test func aModelThatKeepsRunningPastItsInputIsStopped() throws {
    let folder = scratch()
    let lingering = try script("lingering.sh", in: folder, "echo hello; cat > /dev/null; sleep 30")
    let process = try ModelProcess.started(lingering, [], in: folder)
    process.limit = 30
    #expect(process.receive() == "hello")
    #expect(!process.ended)
    let start = Date()
    // Stopped, it ends at once: it isn't killed, nor kept waiting for its limit.
    #expect(process.close() == nil)
    #expect(Date().timeIntervalSince(start) < 10)
    #expect(process.ended)
  }

  @Test func aModelThatIgnoresBeingStoppedIsKilledAtItsLimit() throws {
    let folder = scratch()
    // It ignores SIGTERM, as does what it starts, which holds its output open.
    let stubborn = try script(
      "stubborn.sh", in: folder, "trap '' TERM; echo hello; sleep 30 & wait")
    let process = try ModelProcess.started(stubborn, [], in: folder)
    process.limit = 2
    #expect(process.receive() == "hello")
    let start = Date()
    let warning = process.close()
    let waited = Date().timeIntervalSince(start)
    #expect(
      warning
        == "proptastic: the model \(stubborn.path) didn't end within 2 seconds of being stopped, "
        + "so it was killed")
    #expect(waited >= 2 && waited < 10)
    // Its output ends at once: what it started was killed with it, as its process group.
    #expect(process.receive() == nil)
    #expect(Date().timeIntervalSince(start) < 10)
  }

  @Test func aModelKilledAtItsLimitIsWarnedOf() async throws {
    let folder = scratch()
    let model = try doubling("double.sh", in: folder, hello: doublingHello)
    let stubborn = try script(
      "stubborn.sh", in: folder, "trap '' TERM; sh \"\(model.path)\"; sleep 30")
    let warned = Said()
    let reporting = Reporting(say: { _ in }, tell: { _ in }, warn: { text in warned.add(text) })
    let starting = { (_: Settings) throws(ModelFailure) -> ModelSession in
      let process: ModelProcess
      do {
        process = try ModelProcess.started(stubborn, [], in: folder)
      } catch {
        throw ModelFailure(description: String(describing: error))
      }
      process.limit = 1
      return try ModelSession(kind: "command", over: process)
    }
    let digits = forAll(Digit()).seed(0x5eed).tries(5)
    await digits.follows(reporting: reporting, starting: starting) { digit in digit * 2 }
    #expect(
      warned.all == [
        "proptastic: the model \(stubborn.path) didn't end within 1 seconds of being stopped, so "
          + "it was killed"
      ])
  }

  /// The hang this guards against: a model that had ended, while Foundation hadn't heard it
  /// had, kept `close` waiting for good. On Linux, Foundation hears of a child's end once every
  /// process holding what the child was started with has let go, so a model leaving a process
  /// behind has ended long before Foundation hears; on a Mac it hears at once, so there this
  /// proves nothing, and says so as a known issue.
  @Test func aModelThatEndedIsClosedThoughFoundationHasntHeard() throws {
    let folder = scratch()
    let probeFlag = folder.appendingPathComponent("probe")
    let modelFlag = folder.appendingPathComponent("model")
    defer {
      try? FileManager.default.removeItem(at: probeFlag)
      try? FileManager.default.removeItem(at: modelFlag)
    }
    if try foundationHears(leavingBehind(probeFlag), within: 1) {
      withKnownIssue("Foundation heard at once that a process leaving one behind ended") {
        Issue.record("this platform's Foundation can't be kept from hearing: nothing is tested")
      }
    }
    let model = try script("leaving.sh", in: folder, "echo hello; " + leavingBehind(modelFlag))
    let process = try ModelProcess.started(model, [], in: folder)
    process.limit = 30
    #expect(process.receive() == "hello")
    let start = Date()
    #expect(process.close() == nil)
    #expect(Date().timeIntervalSince(start) < 10)
    #expect(process.ended)
  }

  @Test func aModelThatCantRunOrSaysNothingSaysWhy() async throws {
    let folder = scratch()
    _ = try script("garbled.sh", in: folder, "echo hello")
    let garbled = await followed(command("./garbled.sh"), in: folder) { digit in digit }
    #expect(
      garbled == [
        "proptastic: the model's first line, naming the model and its outcomes, isn't a JSON "
          + "object: hello"
      ])
    let unformatted = folder.appendingPathComponent("unformatted")
    try executable(Data([0, 1, 2, 3]), at: unformatted)
    let unrun = await followed(command("./unformatted"), in: folder) { digit in digit }
    #expect(unrun.count == 1)
    #expect(
      try #require(unrun.first).hasPrefix("proptastic: couldn't start the model ./unformatted ("))
    let bin = folder.appendingPathComponent("models/lean/.lake/build/bin")
    _ = try script("silent", in: bin, "exit 0")
    let silent = await followed(lean("Silent"), in: folder) { digit in digit }
    #expect(silent == ["proptastic: the model stopped without a word"])
  }

  @Test func aLineEndingInAReturnIsReadWithoutIt() throws {
    let folder = scratch()
    let script = folder.appendingPathComponent("crlf.sh")
    try executable(Data("#!/bin/sh\nprintf '{}\\r\\n\\377\\ntail'\n".utf8), at: script)
    let process = try ModelProcess.started(script, [], in: folder)
    #expect(process.receive() == "{}")
    #expect(process.receive() == "")
    #expect(process.receive() == "tail")
    #expect(process.receive() == nil)
    process.close()
  }
}
