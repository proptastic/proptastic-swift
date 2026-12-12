// SS1 spike: how a property's check learns that a try failed, and quiets the failures of every
// try but the one it reports. Not proptastic's design: just enough to measure.
#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif
import Testing

/// A failing try, as the runner saw it.
public struct Seen: Sendable, CustomStringConvertible {
  public var thrown: String?
  public var issues: [String]
  public var failed: Bool { thrown != nil || !issues.isEmpty }
  public var description: String { "thrown=\(thrown ?? "-") issues=\(issues)" }
}

final class Box: @unchecked Sendable {
  var issues: [String] = []
}

/// What a run of a property did: tries run, the first failing input and the shrunk one.
public struct Outcome: Sendable, CustomStringConvertible {
  public var tries = 0
  public var firstFailing: [Int]?
  public var shrunk: [Int]?
  public var seenAtShrunk: Seen?
  public var description: String {
    "tries=\(tries) first=\(firstFailing.map { "\($0)" } ?? "-") shrunk=\(shrunk.map { "\($0)" } ?? "-") seen=\(seenAtShrunk.map { "\($0)" } ?? "-")"
  }
}

/// Lists of small integers from a fixed generator, so every run draws the same.
func draws() -> [[Int]] {
  var state: UInt64 = 0x9E37_79B9_7F4A_7C15
  func next() -> Int {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((state >> 33) % 20)
  }
  return (0..<100).map { _ in (0..<next() % 8).map { _ in next() } }
}

/// Smaller lists to try, first the shortest.
func smaller(_ list: [Int]) -> [[Int]] {
  var out: [[Int]] = []
  for index in list.indices { var copy = list; copy.remove(at: index); out.append(copy) }
  for index in list.indices where list[index] > 0 {
    var copy = list; copy[index] = list[index] / 2; out.append(copy)
  }
  return out
}

/// Runs tries and shrinks with `attempt` saying what each try did.
func search(_ attempt: ([Int]) async -> Seen) async -> Outcome {
  var outcome = Outcome()
  for input in draws() {
    outcome.tries += 1
    let seen = await attempt(input)
    if seen.failed {
      outcome.firstFailing = input
      var current = input
      var currentSeen = seen
      var improved = true
      while improved {
        improved = false
        for candidate in smaller(current) {
          let candidateSeen = await attempt(candidate)
          if candidateSeen.failed {
            current = candidate; currentSeen = candidateSeen; improved = true; break
          }
        }
      }
      outcome.shrunk = current
      outcome.seenAtShrunk = currentSeen
      return outcome
    }
  }
  return outcome
}

// MARK: way A, an issue-handling trait's scope, called by the library around each try

/// Each try inside `IssueHandlingTrait.compactMapIssues`'s scope: the issue is kept and dropped.
public func checkA(
  sourceLocation: SourceLocation = #_sourceLocation,
  _ body: @escaping @Sendable ([Int]) throws -> Void
) async -> Outcome {
  let outcome = await search { input in await tryA(input, body) }
  report(outcome, sourceLocation)
  return outcome
}

func tryA(_ input: [Int], _ body: @escaping @Sendable ([Int]) throws -> Void) async -> Seen {
  let box = Box()
  let lock = Mutex()
  var thrown: String?
  let trait = IssueHandlingTrait.compactMapIssues { issue in
    lock.with { box.issues.append(String(describing: issue)) }
    return nil
  }
  guard let test = Test.current else { return Seen(thrown: "no Test.current", issues: []) }
  do {
    try await trait.provideScope(for: test, testCase: Test.Case.current) {
      try body(input)
    }
  } catch {
    thrown = String(describing: error)
  }
  return Seen(thrown: thrown, issues: lock.with { box.issues })
}

// MARK: way B, withKnownIssue with a matcher, synchronous

/// Each try inside `withKnownIssue(isIntermittent: true)`, its matcher recording what it saw.
public func checkB(
  sourceLocation: SourceLocation = #_sourceLocation,
  _ body: @escaping @Sendable ([Int]) throws -> Void
) -> Outcome {
  var outcome = Outcome()
  let semaphore = DispatchLikeSemaphore()
  let result = ResultBox()
  Task {
    let found = await search { input in tryB(input, body) }
    result.outcome = found
    semaphore.signal()
  }
  semaphore.wait()
  outcome = result.outcome ?? outcome
  report(outcome, sourceLocation)
  return outcome
}

func tryB(_ input: [Int], _ body: @escaping @Sendable ([Int]) throws -> Void) -> Seen {
  let box = Box()
  var thrown: String?
  try? withKnownIssue("proptastic try", isIntermittent: true) {
    do { try body(input) } catch {
      thrown = String(describing: error)
      throw error
    }
  } matching: { issue in
    box.issues.append(String(describing: issue))
    return true
  }
  return Seen(thrown: thrown, issues: box.issues)
}

// MARK: way C, the plain closure: only a throw is seen

/// Sees only what throws; an `#expect` inside records itself on every try.
public func checkC(
  sourceLocation: SourceLocation = #_sourceLocation,
  _ body: @escaping @Sendable ([Int]) throws -> Void
) async -> Outcome {
  let outcome = await search { input in
    do { try body(input); return Seen(thrown: nil, issues: []) } catch {
      return Seen(thrown: String(describing: error), issues: [])
    }
  }
  report(outcome, sourceLocation)
  return outcome
}

func report(_ outcome: Outcome, _ sourceLocation: SourceLocation) {
  guard let shrunk = outcome.shrunk else { return }
  Issue.record("property failed\n\n  xs = \(shrunk)\n  tries: \(outcome.tries)", sourceLocation: sourceLocation)
}

// MARK: helpers

final class Mutex: @unchecked Sendable {
  private var raw = pthread_mutex_t()
  init() { pthread_mutex_init(&raw, nil) }
  func with<T>(_ body: () -> T) -> T {
    pthread_mutex_lock(&raw); defer { pthread_mutex_unlock(&raw) }
    return body()
  }
}

final class ResultBox: @unchecked Sendable { var outcome: Outcome? }

final class DispatchLikeSemaphore: @unchecked Sendable {
  private var raw = sem_t()
  init() { sem_init(&raw, 0, 0) }
  func wait() { sem_wait(&raw) }
  func signal() { sem_post(&raw) }
}

// MARK: identity and the terminal

/// What the running test is, as proptastic would key its stream on it.
public func identity() -> String {
  guard let test = Test.current else { return "no Test.current" }
  let testCase = Test.Case.current.map { String(describing: $0) } ?? "-"
  return "name=\(test.name) id=\(test.id) displayName=\(test.displayName ?? "-") at=\(test.sourceLocation) case=\(testCase)"
}

public func terminal() -> String {
  let env = ProcessInfo_env()
  return "stdout tty=\(isatty(1) == 1) stderr tty=\(isatty(2) == 1) TERM=\(env["TERM"] ?? "-") NO_COLOR=\(env["NO_COLOR"] ?? "-") parallel? thread=\(pthread_self())"
}

func ProcessInfo_env() -> [String: String] {
  var out: [String: String] = [:]
  var pointer = environ
  while let entry = pointer.pointee {
    let text = String(cString: entry)
    if let eq = text.firstIndex(of: "=") { out[String(text[..<eq])] = String(text[text.index(after: eq)...]) }
    pointer += 1
  }
  return out
}
