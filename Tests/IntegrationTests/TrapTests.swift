import Foundation
import Testing

@testable import Proptastic

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

/// The part a test binary started by these tests plays: `crash`, the run a try traps in; `next`,
/// the run after it. Unset, a test runs as itself.
let part = "PROPTASTIC_TEST_TRAP_PART"

/// What a process said, both its outputs as one, and how it ended.
struct Ended {
  let said: String
  let status: Int32
  let signalled: Bool
}

/// The test binary, run for the running test alone, with `environment` on top of this process's
/// but for its settings of proptastic: waited for on a thread of proptastic's own, as a wait for a process mustn't block a thread of
/// Swift's cooperative pool.
func runAgain(_ environment: [String: String]) async throws -> Ended {
  let id = String(describing: try #require(Test.current).id)
  return try await onAHand { Result { try ran(environment, id: id) } }.get()
}

/// The test binary, run for the test `id` alone, with `environment` on top of this process's.
private func ran(_ environment: [String: String], id: String) throws -> Ended {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
  process.arguments = childArguments(Array(CommandLine.arguments.dropFirst()), id: id)
  // Not this process's settings: mutastic, for one, turns replay off, and a crash is shrunk by it.
  let inherited = ProcessInfo.processInfo.environment.filter { name, _ in
    !name.hasPrefix("PROPTASTIC_") || name.hasPrefix("PROPTASTIC_TEST_")
  }
  process.environment = inherited.merging(environment) { _, given in given }
  let output = Pipe()
  process.standardOutput = output
  process.standardError = output
  try process.run()
  let said = output.fileHandleForReading.readDataToEndOfFile()
  process.waitUntilExit()
  return Ended(
    said: String(bytes: said, encoding: .utf8) ?? "", status: process.terminationStatus,
    signalled: process.terminationReason == .uncaughtSignal)
}

/// Hands a trap on to a handler that ends the process with 70 for a fault, an instruction that
/// trapped, and 71 for a signal raised, so a test sees the handler that was there before reached
/// with the signal's own details, and the process's coverage is still written, as it is on `exit`.
func endingWith70Or71() {
  var action = sigaction()
  #if canImport(Glibc)
    action.__sigaction_handler.sa_sigaction = { _, info, context in
      exit(Signals.isFault(info, context) ? 70 : 71)
    }
  #else
    action.__sigaction_u.__sa_sigaction = { _, info, context in
      exit(Signals.isFault(info, context) ? 70 : 71)
    }
  #endif
  action.sa_flags = SA_SIGINFO
  sigaction(SIGILL, &action, nil)
  sigaction(SIGTRAP, &action, nil)
}

/// Sends the process `SIGTRAP` with this thread's blocked, so it reaches another thread, as
/// Darwin's `raise` sends one from a worker thread; then waits for it to end the process.
func sentToTheProcess() -> Never {
  var trap = sigset_t()
  sigemptyset(&trap)
  sigaddset(&trap, SIGTRAP)
  pthread_sigmask(SIG_BLOCK, &trap, nil)
  kill(getpid(), SIGTRAP)
  while true { sleep(1) }
}

/// The integration tier: each test starts the test binary again, as a crash's replay does (S10).
@Suite struct TrapTests {
  /// A list of digits up to 19, used as indices into a table of 10: any of 10 or more traps.
  func indexing() async {
    await forAll(lists(0...19)).seed(0x5eed).check { digits in
      let table = Array(repeating: 0, count: 10)
      for digit in digits { _ = table[digit] }
    }
  }

  /// Plays the part this process was started for, if it was: whether it did.
  func played() async -> Bool {
    switch ProcessInfo.processInfo.environment[part] {
    case "crash":
      endingWith70Or71()
      await indexing()
    case "next": await indexing()
    default: return false
    }
    return true
  }

  @Test func aTrapIsNamedThenShrunkInChildProcessesOnTheNextRun() async throws {
    if await played() { return }
    let files = [
      "PROPTASTIC_DIR": scratch().path, "PROPTASTIC_CORPUS": "off", "SWIFT_BACKTRACE": "enable=no",
    ]
    let crash = try await runAgain(files.merging([part: "crash"]) { _, given in given })
    #expect(crash.status == 70 && !crash.signalled)
    let named = """
      proptastic: aTrapIsNamedThenShrunkInChildProcessesOnTheNextRun() crashed (seed 0x5eed); \
      its next run replays the crashing try in child processes and shrinks it
        rerun: PROPTASTIC_SEED=0x5eed swift test --filter \
      'IntegrationTests.TrapTests/aTrapIsNamedThenShrunkInChildProcessesOnTheNextRun\\('
      """
    let fatal = try #require(crash.said.range(of: "Fatal error: Index out of range"))
    #expect(crash.said[fatal.upperBound...].contains(named))
    let next = try await runAgain(files.merging([part: "next"]) { _, given in given })
    // Reported as any failure, and the run ends there: the test fails, the process doesn't crash.
    #expect(next.status == 1 && !next.signalled)
    #expect(next.said.contains("Fatal error: Index out of range"))
    #expect(
      next.said.contains(
        "aTrapIsNamedThenShrunkInChildProcessesOnTheNextRun() crashed on try 1 (seed 0x5eed), "
          + "shrunk in"))
    #expect(next.said.contains("  shrunk counterexample: [10]"))
  }

  /// A run of steps that walks on past the way it was asked for, and then traps, is run again as
  /// far as it went.
  @Test func aTrapOnAWalkIsShownWithTheStepsItTook() async throws {
    let turns = steps { 0 }.step("turn", integers(Int.self).atLeast(0).atMost(1)) { at, by in
      precondition(at != 1 || by != 1, "stuck")
      at += by
    }
    let property = forAll(turns).inEveryState { at in at }
    property.property.places?.walksAfter = 0
    switch ProcessInfo.processInfo.environment[part] {
    case "crash":
      endingWith70Or71()
      return await property.check()
    case "next": return await property.check()
    default: break
    }
    let files = [
      "PROPTASTIC_DIR": scratch().path, "PROPTASTIC_CORPUS": "off", "SWIFT_BACKTRACE": "enable=no",
    ]
    let crash = try await runAgain(files.merging([part: "crash"]) { _, given in given })
    #expect(crash.status == 70 && !crash.signalled)
    let next = try await runAgain(files.merging([part: "next"]) { _, given in given })
    #expect(next.status == 1 && !next.signalled)
    #expect(next.said.contains("  shrunk counterexample: 2 steps"))
  }

  @Test func aSignalRaisedInATryReachesTheHandlerThatWasThereBefore() async throws {
    if ProcessInfo.processInfo.environment[part] == "raised" {
      endingWith70Or71()
      return await forAll(0...1).tries(1).check { _ in sentToTheProcess() }
    }
    let raised = try await runAgain([
      part: "raised", "PROPTASTIC_DIR": scratch().path, "PROPTASTIC_CORPUS": "off",
    ])
    #expect(raised.status == 71 && !raised.signalled)
    #expect(
      raised.said.contains(
        "proptastic: aSignalRaisedInATryReachesTheHandlerThatWasThereBefore() crashed"))
  }
}

/// A new, empty folder of a test's own under the system's temporary folder.
func scratch() -> URL {
  let folder = FileManager.default.temporaryDirectory
    .appendingPathComponent("proptastic-tests-\(UUID().uuidString)")
  try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  return folder
}
