import Foundation
import Testing

/// One run of a property inside the running test: its name, seed and tries, settled before the
/// first try, and how each try is run and judged.
struct Run {
  let test: Test
  let name: String
  let seed: Seed
  let tries: Int
  let reporting: Reporting
  /// The settings it started with.
  var settings = Settings()
  /// Where its seed came from, as the manifest says it: `chain`, `setting` or `random`.
  var seeded = "random"
  /// When it started.
  var started = Date()
  /// What it leaves for the CLI and the next run; nil in proptastic's own tests, which leave
  /// nothing.
  var kept: Kept?
  /// How the test process was started, which says how its failures are printed.
  var launch: Launch = [:]

  /// What the property itself asked for, before the environment has its say.
  struct Asked {
    var tries: Int?
    var seed: Seed?
  }

  /// The run inside `test`, or nil when it can't start, having said why through `reporting`: no
  /// running test to key the stream on and report to, or a setting `launch` gives that can't be
  /// read.
  static func starting(_ asked: Asked, in test: Test?, launch: Launch, reporting: Reporting)
    -> Run?
  {
    guard let test else {
      reporting.say("proptastic: check found no running test: run it inside a Swift Testing @Test")
      return nil
    }
    let settings: Settings
    do {
      settings = try Settings(environment: launch.environment)
    } catch {
      reporting.say(error.description)
      return nil
    }
    let seed = asked.seed ?? settings.seed ?? Seed(.random(in: .min ... .max))
    var run = Run(
      test: test, name: test.name, seed: seed, tries: settings.tries ?? asked.tries ?? 100,
      reporting: reporting)
    run.settings = settings
    run.launch = launch
    run.seeded = asked.seed != nil ? "chain" : settings.seed != nil ? "setting" : "random"
    return run
  }

  /// Runs one try, in a scope that keeps every issue the try records from the test (S7), and
  /// says how it went; what it said to `target` goes to `scores`, where the run counts it.
  func attempt(_ body: @escaping () throws -> Void, scoring scores: Scores? = nil) async
    -> Outcome
  {
    let tried = Tried(body)
    let scope = IssueHandlingTrait.compactMapIssues { issue in
      tried.record(issue)
      return nil
    }
    // The scope rethrows only what the try threw, which `tried` has kept already.
    await Scores.$current.withValue(scores) {
      try? await scope.provideScope(for: test, testCase: Test.Case.current) { tried.run() }
    }
    return tried.outcome
  }

  /// Records `failure`, once, at the property's line: the check's message, then proptastic's
  /// report, painted where colour is on.
  func report(_ failure: Failure) {
    let report = failure.rendered(width: width)
    reporting.say(
      Proptastic.failure(failure.message, header: colours ? Colour.painted(report) : report))
  }

  /// Prints a pass's `line`, painted where colour is on.
  func tell(_ line: String) {
    reporting.tell(colours ? Colour.painted(line) : line)
  }

  /// The width a report's line may reach: `COLUMNS`, at least 40, else 100.
  var width: Int { lineWidth(columns: launch.environment["COLUMNS"]) }

  /// Whether its reports are painted, as `PROPTASTIC_COLOR` and the environment say (E5).
  var colours: Bool {
    let reading = settings.agent || settings.mutant != nil
    return Colour.on(settings.color, environment: launch.environment, reading: reading)
  }

  /// The line that runs the test again from `seed`; none where the chain fixes the seed, as the
  /// test's own `.seed(…)` wins over the variable, or where the host can't be told.
  func rerun(from seed: Seed) -> String? {
    guard seeded != "chain" else { return nil }
    return Rerun.line(test.id, seed: seed, launch: launch, commands: settings.commands)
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
  /// Where a pass's line goes: the test's output, or, in proptastic's own tests, nowhere unless
  /// the test keeps it.
  var tell: (String) -> Void = { _ in }
  /// Where a warning goes that leaves the run passing: stderr, or, in proptastic's own tests,
  /// nowhere unless the test keeps it.
  var warn: (String) -> Void = { _ in }

  /// Each report an issue of the running test, recorded at `sourceLocation`; each pass's line
  /// printed, and each warning written to stderr.
  static func issues(at sourceLocation: SourceLocation) -> Reporting {
    Reporting(
      say: { text in Issue.record(Comment(rawValue: text), sourceLocation: sourceLocation) },
      tell: { line in print(line) },
      warn: { warning in FileHandle.standardError.write(Data((warning + "\n").utf8)) })
  }
}

/// How a try went.
enum Outcome: Equatable {
  case passed
  /// `assume` skipped it.
  case discarded
  /// It threw or recorded an issue: what they said, and how.
  case failed(Fault)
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
        return .failed(Fault(message: issues.joined(separator: "\n"), kind: .issue(at: place)))
      }
      guard let thrown else { return .passed }
      if thrown is Discarded { return .discarded }
      let type = String(reflecting: Swift.type(of: thrown))
      return .failed(Fault(message: String(describing: thrown), kind: .thrown(type: type)))
    }
  }
}
