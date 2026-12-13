import Foundation
import Testing

/// One run of a property inside the running test: its name, seed and tries, settled before the
/// first try, and how each try is run and judged.
struct Run {
  let test: Test
  let name: String
  let seed: Seed
  let tries: Int
  /// Whether a failure is shrunk: unless `PROPTASTIC_SHRINK` says `false`.
  let shrinking: Bool
  let reporting: Reporting

  /// What the property itself asked for, before the environment has its say.
  struct Asked {
    var tries: Int?
    var seed: Seed?
  }

  /// The run inside `test`, or nil when it can't start, having said why through `reporting`: no
  /// running test to key the stream on and report to, or a setting that can't be read.
  static func starting(
    _ asked: Asked, in test: Test?, environment: [String: String], reporting: Reporting
  ) -> Run? {
    guard let test else {
      reporting.say("proptastic: check found no running test: run it inside a Swift Testing @Test")
      return nil
    }
    let settings: Settings
    do {
      settings = try Settings(environment: environment)
    } catch {
      reporting.say(error.description)
      return nil
    }
    let seed = asked.seed ?? settings.seed ?? Seed(.random(in: .min ... .max))
    return Run(
      test: test, name: test.name, seed: seed, tries: settings.tries ?? asked.tries ?? 100,
      shrinking: settings.shrink, reporting: reporting)
  }

  /// Runs one try, in a scope that keeps every issue the try records from the test (S7), and
  /// says how it went.
  func attempt(_ body: @escaping () throws -> Void) async -> Outcome {
    let tried = Tried(body)
    let scope = IssueHandlingTrait.compactMapIssues { issue in
      tried.record(issue)
      return nil
    }
    // The scope rethrows only what the try threw, which `tried` has kept already.
    try? await scope.provideScope(for: test, testCase: Test.Case.current) { tried.run() }
    return tried.outcome
  }

  /// Records the failure, once, at the property's line: the check's message, the header, then
  /// the counterexample under `key`, `shrunk counterexample` or `counterexample`, and any warning.
  func report(
    _ message: String, header: String, key: String, counterexample: String, warning: String? = nil
  ) {
    let warned = warning.map { warning in "\n  ! " + warning } ?? ""
    let facts = "\(header)\n  \(key): \(counterexample)\(warned)"
    reporting.say(failure(message, header: facts))
  }

  /// Records that the run gave up: too many tries discarded for the checks it made.
  func giveUp(_ count: Count) {
    let total = count.tried + count.discarded
    // The most, and of two that discarded as many, the first by name, as Rust's map orders them.
    var (by, most) = ("assume", 0)
    for cause in count.discards.keys.sorted() {
      if let discarded = count.discards[cause], discarded > most {
        (by, most) = (cause, discarded)
      }
    }
    let percent = (100 * most + total / 2) / total
    let were = count.tried == 1 ? "was" : "were"
    let text = """
      proptastic: \(name) gave up after \(counted(total, "try", "tries")): \(by) rejected \
      \(percent)% of them (\(grouped(most))), so only \(grouped(count.tried)) \(were) checked.
      Build values that meet it, in place of discarding the rest: combine domains so every value \
      qualifies, as in
        forAll(domain(integers(), integers()) { a, b in (min(a, b), max(a, b)) })
      """
    reporting.say(text)
  }
}

/// Where a run's reports go: to the running test, at the property's line, as one issue each;
/// or, in proptastic's own tests, wherever the test keeps them.
struct Reporting {
  let say: (String) -> Void

  /// Each report an issue of the running test, recorded at `sourceLocation`.
  static func issues(at sourceLocation: SourceLocation) -> Reporting {
    Reporting { text in Issue.record(Comment(rawValue: text), sourceLocation: sourceLocation) }
  }
}

/// How a try went.
enum Outcome: Equatable {
  case passed
  /// `assume` skipped it.
  case discarded
  /// It threw or recorded an issue: what they said, and how.
  case failed(Failure)
}

/// One try's check, and what it threw and recorded. Shared with the issue scope's handler, which
/// Swift Testing calls on the try's own task, so a lock keeps it whole.
final class Tried: @unchecked Sendable {
  private let body: () throws -> Void
  private let lock = NSLock()
  private var thrown: (any Error)?
  private var issues: [String] = []
  /// Where the first issue was recorded, where Swift Testing knows.
  private var place: String?

  init(_ body: @escaping () throws -> Void) {
    self.body = body
  }

  func run() {
    do { try body() } catch { lock.withLock { thrown = error } }
  }

  func record(_ issue: Issue) {
    let said = ([String(describing: issue.kind)] + issue.comments.map(\.rawValue))
    let at = issue.sourceLocation.map { at in "\(at.fileID):\(at.line):\(at.column)" }
    lock.withLock {
      place = issues.isEmpty ? at : place
      issues.append(said.joined(separator: "\n"))
    }
  }

  /// Failed when it recorded an issue or threw anything but `assume`'s discard; an issue's own
  /// words win over the error `#require` throws beside it.
  var outcome: Outcome {
    lock.withLock {
      if !issues.isEmpty {
        return .failed(Failure(message: issues.joined(separator: "\n"), kind: .issue(at: place)))
      }
      guard let thrown else { return .passed }
      if thrown is Discarded { return .discarded }
      let type = String(reflecting: Swift.type(of: thrown))
      return .failed(Failure(message: String(describing: thrown), kind: .thrown(type: type)))
    }
  }
}
