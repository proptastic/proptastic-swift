// SS2 spike: a try that traps ends the whole test process. Record which try was running, say so
// from a signal handler, and on the next run shrink the crashing input in child processes.
// Not proptastic's design: just enough to measure.
import Foundation
import Testing

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

/// Each thread's message for a crash while its try runs, written by the signal handler as it is.
/// Set before a try, cleared after. A plain C buffer, so the handler only reads memory and writes.
nonisolated(unsafe) var inFlightKey = pthread_key_t()
nonisolated(unsafe) var previous: [Int32: sigaction] = [:]

struct Pending {
  var message: UnsafeMutablePointer<CChar>
  var count: Int
  var markFd: Int32
}

/// Installs the handler once, chaining to whatever was installed before (Swift's backtracer).
let installed: Void = {
  pthread_key_create(&inFlightKey, nil)
  for signal in [SIGILL, SIGTRAP, SIGSEGV, SIGBUS, SIGABRT] {
    var action = sigaction()
    #if canImport(Glibc)
      action.__sigaction_handler.sa_sigaction = onCrash
    #else
      action.__sigaction_u.__sa_sigaction = onCrash
    #endif
    action.sa_flags = SA_SIGINFO
    var old = sigaction()
    sigaction(signal, &action, &old)
    previous[signal] = old
  }
}()

func onCrash(_ signal: Int32, _ info: UnsafeMutablePointer<siginfo_t>?, _ context: UnsafeMutableRawPointer?) {
  if let raw = pthread_getspecific(inFlightKey) {
    let pending = raw.assumingMemoryBound(to: Pending.self).pointee
    _ = write(2, pending.message, pending.count)
    _ = write(pending.markFd, "crashed\n", 8)
  }
  // Hand on to the handler that was there before, else die of the signal as we would have.
  if var old = previous[signal] {
    #if canImport(Glibc)
      let chained = old.__sigaction_handler.sa_sigaction
    #else
      let chained = old.__sigaction_u.__sa_sigaction
    #endif
    if old.sa_flags & SA_SIGINFO != 0, let chained {
      sigaction(signal, &old, nil)
      chained(signal, info, context)
      return
    }
    sigaction(signal, &old, nil)
  }
  raise(signal)
}

/// Where a test's in-flight try is written.
func inFlightPath(_ name: String) -> String {
  let safe = name.map { $0.isLetter || $0.isNumber ? $0 : "_" }
  return "/tmp/ss2-\(String(safe)).inflight"
}

/// What a run of a property did.
public struct Outcome: Sendable, CustomStringConvertible {
  public var mode: String
  public var tries = 0
  public var shrunk: [Int]?
  public var children = 0
  public var seconds = 0.0
  public var description: String {
    "mode=\(mode) tries=\(tries) shrunk=\(shrunk.map { "\($0)" } ?? "-") children=\(children) seconds=\(String(format: "%.2f", seconds))"
  }
}

func draws() -> [[Int]] {
  var state: UInt64 = 0x9E37_79B9_7F4A_7C15
  func next() -> Int {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((state >> 33) % 20)
  }
  return (0..<100).map { _ in (0..<next() % 8).map { _ in next() } }
}

func smaller(_ list: [Int]) -> [[Int]] {
  var out: [[Int]] = []
  for index in list.indices { var copy = list; copy.remove(at: index); out.append(copy) }
  for index in list.indices where list[index] > 0 {
    var copy = list; copy[index] = list[index] - 1; out.append(copy)
  }
  return out
}

/// A property over lists of small integers whose check may trap.
public func check(
  sourceLocation: SourceLocation = #_sourceLocation, _ body: ([Int]) -> Void
) -> Outcome {
  _ = installed
  let name = Test.current?.name ?? "unknown"
  let environment = ProcessInfo.processInfo.environment
  // A child: run the one input it was given, and nothing else. A trap ends it with the signal.
  if let input = environment["SS2_CHILD_INPUT"] {
    body(decode(input))
    return Outcome(mode: "child")
  }
  let path = inFlightPath(name)
  if let recorded = try? String(contentsOfFile: path, encoding: .utf8), recorded.hasSuffix("crashed\n") {
    return shrinkInChildren(name: name, recorded: recorded, sourceLocation: sourceLocation)
  }
  return run(name: name, path: path, body)
}

func run(name: String, path: String, _ body: ([Int]) -> Void) -> Outcome {
  let start = Date()
  var outcome = Outcome(mode: "tries")
  let fd = open(path, O_CREAT | O_TRUNC | O_WRONLY, 0o644)
  defer { close(fd); unlink(path) }
  let message = UnsafeMutablePointer<CChar>.allocate(capacity: 512)
  let pending = UnsafeMutablePointer<Pending>.allocate(capacity: 1)
  for input in draws() {
    outcome.tries += 1
    // Before the try: the input, so a crash can be replayed; then the handler's message.
    let line = encode(input) + "\n"
    _ = ftruncate(fd, 0)
    _ = pwrite(fd, line, line.utf8.count, 0)
    _ = lseek(fd, off_t(line.utf8.count), SEEK_SET)
    let text = "\nproptastic: \(name) crashed on a try (\(encode(input))); run it again to shrink it\n"
    let count = text.withCString { strlcpy_(message, $0, 512) }
    pending.pointee = Pending(message: message, count: count, markFd: fd)
    pthread_setspecific(inFlightKey, pending)
    body(input)
    pthread_setspecific(inFlightKey, nil)
  }
  outcome.seconds = Date().timeIntervalSince(start)
  return outcome
}

func strlcpy_(_ to: UnsafeMutablePointer<CChar>, _ from: UnsafePointer<CChar>, _ size: Int) -> Int {
  var index = 0
  while index < size - 1, from[index] != 0 { to[index] = from[index]; index += 1 }
  to[index] = 0
  return index
}

/// The crashing input, shrunk by running each candidate in a child process of its own.
func shrinkInChildren(name: String, recorded: String, sourceLocation: SourceLocation) -> Outcome {
  let start = Date()
  var outcome = Outcome(mode: "replay")
  unlink(inFlightPath(name))
  var current = decode(String(recorded.split(separator: "\n")[0]))
  guard crashes(current, name: name, outcome: &outcome) else {
    Issue.record("the recorded crash didn't happen again: \(current)", sourceLocation: sourceLocation)
    return outcome
  }
  var improved = true
  while improved {
    improved = false
    for candidate in smaller(current) where crashes(candidate, name: name, outcome: &outcome) {
      current = candidate; improved = true; break
    }
  }
  outcome.shrunk = current
  outcome.seconds = Date().timeIntervalSince(start)
  Issue.record("property crashed\n\n  xs = \(encode(current))\n  (shrunk in \(outcome.children) child processes)", sourceLocation: sourceLocation)
  return outcome
}

/// Whether the input traps, run alone in a child: the test binary, filtered to this one test.
func crashes(_ input: [Int], name: String, outcome: inout Outcome) -> Bool {
  let testID = Test.current.map { "\($0.id)" } ?? name
  outcome.children += 1
  let process = Process()
  process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
  let filter = NSRegularExpression.escapedPattern(for: testID)
  process.arguments = childArguments(filter: filter)
  var environment = ProcessInfo.processInfo.environment
  environment["SS2_CHILD_INPUT"] = encode(input)
  environment["SWIFT_BACKTRACE"] = "enable=no"
  process.environment = environment
  process.standardOutput = FileHandle.nullDevice
  process.standardError = FileHandle.nullDevice
  try? process.run()
  process.waitUntilExit()
  return process.terminationReason == .uncaughtSignal
}

/// The arguments the test binary was started with, its own filters swapped for this test's.
func childArguments(filter: String) -> [String] {
  var out: [String] = []
  var skip = false
  for argument in CommandLine.arguments.dropFirst() {
    if skip { skip = false; continue }
    if argument == "--filter" { skip = true; continue }
    out.append(argument)
  }
  return out + ["--filter", filter]
}

func encode(_ input: [Int]) -> String { "[" + input.map(String.init).joined(separator: ", ") + "]" }
func decode(_ text: String) -> [Int] {
  text.trimmingCharacters(in: CharacterSet(charactersIn: "[] \n")).split(separator: ",").compactMap {
    Int($0.trimmingCharacters(in: .whitespaces))
  }
}

/// What the process was started with, for the README.
public func arguments() -> [String] { CommandLine.arguments }
