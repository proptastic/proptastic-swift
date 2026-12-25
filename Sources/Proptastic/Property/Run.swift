import Foundation
import Testing

/// One run of a property inside the running test: its name, seed and tries, settled before the
/// first try, and how each try is run and judged.
struct Run {
  let tested: Tested
  /// The name its random stream is keyed on, the test's own.
  let name: String
  let seed: Seed
  let tries: Int
  var reporting: Reporting
  /// The settings it started with.
  var settings = Settings()
  /// Where its seed came from, as the manifest says it: `chain`, `setting` or `random`.
  var seeded = "random"
  /// When it started.
  var started = Date()
  /// How long it has taken so far, as its budget reads it.
  var elapsed = Stopwatch.current.start()
  /// What it leaves for the CLI and the next run; nil in proptastic's own tests, which leave
  /// nothing.
  var kept: Kept?
  /// Its running file, written before each try so a try that traps is named and replayed (S10);
  /// nil when it keeps none.
  var watch: Watch?
  /// How the test process was started, which says how its failures are printed.
  var launch: Launch = [:]
  /// The model or the spec it follows, which a pass is held to; nil when it follows none.
  var following: (any Floor)?
  /// What a pass counts its tries as: tries, runs, or runs on threads.
  var unit = HowSure.Unit.tries
  /// The counterexample its last run saved, replayed first; nil when none was, or it keeps none.
  var saved: Counterexample?
  /// What its counted tries marked with `classify` and `require`, shared by every copy of it.
  var labels = Labels()
  /// How big its counted tries' sized values came out, shared by every copy of it.
  var sizes = Sizes()

  /// What the property itself asked for, before the environment has its say.
  struct Asked {
    var tries: Int?
    /// The tries it makes when it doesn't say.
    var byDefault = triesByDefault
    var seed: Seed?
  }

  /// The run inside `tested`, or nil when it can't start, having said why through `reporting`: no
  /// running test to key the stream on and report to, or a setting `launch` gives that can't be
  /// read.
  static func starting(_ asked: Asked, in tested: Tested?, launch: Launch, reporting: Reporting)
    -> Run?
  {
    guard let tested else {
      reporting.say(
        "proptastic: check found no running test: run it inside a Swift Testing @Test or an "
          + "XCTest method")
      return nil
    }
    let settings: Settings
    do {
      settings = try Settings(environment: launch.environment)
    } catch {
      let commands = Settings.given(.commands, in: launch.environment)
      reporting.say(
        error.said { seed in
          Rerun.line(tested.id, seed: seed, launch: launch, commands: commands)
        })
      return nil
    }
    let seed = asked.seed ?? settings.seed ?? Seed(.random(in: .min ... .max))
    var run = Run(
      tested: tested, name: tested.name, seed: seed,
      tries: settings.tries(chain: asked.tries ?? asked.byDefault), reporting: reporting)
    run.settings = settings
    run.launch = launch
    run.seeded = asked.seed != nil ? "chain" : settings.seed != nil ? "setting" : "random"
    return run
  }

  /// Runs one try, `trying` where it's said, in a scope that keeps every issue the try records
  /// from the test (S7), and says how it went; what it said to `target` goes to `scores`, where
  /// the run counts it. Under XCTest, where there's no such scope, a `PropertyTestCase` keeps
  /// them (S9). A try said is written to the running file first, so
  /// should it trap, the next run replays it.
  func attempt(
    _ trying: Trying? = nil, _ body: @escaping () throws -> Void, scoring scores: Scores? = nil
  ) async -> Outcome {
    await Scores.$current.withValue(scores) { await attempted(trying, body) }
  }

  /// One try, as `attempt` runs it, inside its scores' scope.
  private func attempted(_ trying: Trying?, _ body: @escaping () throws -> Void) async -> Outcome {
    let tried = Tried(body)
    let watch = self.watch
    guard let test = tested.test else {
      await Tried.whereXCTestRecords { Self.watched(trying, by: watch, tried.runUnderXCTest) }
      return tried.outcome
    }
    let scope = IssueHandlingTrait.compactMapIssues { issue in
      tried.record(issue)
      return nil
    }
    // The scope rethrows only what the try threw, which `tried` has kept already.
    try? await scope.provideScope(for: test, testCase: Test.Case.current) {
      Self.watched(trying, by: watch, tried.run)
    }
    return tried.outcome
  }

  /// Runs `body`, written to `watch`'s running file as `trying` first where both are said.
  private static func watched(_ trying: Trying?, by watch: Watch?, _ body: () -> Void) {
    guard let watch, let trying else { return body() }
    watch.around(trying, body)
  }

  /// Records `failure`, once, at the property's line: the check's message, then proptastic's
  /// report, painted where colour is on; or, where an agent reads it, both fenced as data under
  /// `verdict` and the rules.
  func report(_ failure: Failure, verdict: String) {
    let report = failure.rendered(width: width)
    if settings.agent {
      return reporting.say(
        Agent.wrapped(verdict, Proptastic.failure(failure.message, header: report)))
    }
    reporting.say(
      Proptastic.failure(failure.message, header: colours ? Colour.painted(report) : report))
  }

  /// Prints a pass's `line`, painted where colour is on.
  func tell(_ line: String) {
    reporting.tell(colours ? Colour.painted(line) : line)
  }

  /// The test as its reports name it: its name, then its display name where it has one.
  var shown: String { tested.shown }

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
    return Rerun.line(tested.id, seed: seed, launch: launch, commands: settings.commands)
  }

  /// Counts a try discarded `by` a cause in `count`: whether the run goes on, as it does until
  /// more than `discardsPerTry` were discarded for each of the `tries` asked for, when it gives
  /// up, saying so.
  func goesOn(_ count: inout Count, discardedBy by: String, of tries: Int) -> Bool {
    guard count.discard(by: by, of: tries) else {
      giveUp(count)
      return false
    }
    return true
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
      proptastic: \(shown) gave up after \(counted(total, "try", "tries")): \(by) rejected \
      \(percent)% of them (\(grouped(most))), so only \(grouped(count.tried)) \(were) checked.
      Build values that meet it, in place of discarding the rest: combine domains so every value \
      qualifies, as in
        forAll(domain(integers(), integers()) { a, b in (min(a, b), max(a, b)) })
      """
    reporting.say(text)
    ended(.gaveUp, [by], after: count.made, text)
  }
}

/// Where a run's reports go: to the running test, at the property's line, as one issue each;
/// or, in proptastic's own tests, wherever the test keeps them.
struct Reporting {
  let say: (String) -> Void
  /// Where a pass's lines go: the test's standard output.
  var tell: (String) -> Void = { line in print(line) }
  /// Where a warning goes that leaves the run passing: stderr, or, in proptastic's own tests,
  /// nowhere unless the test keeps it.
  var warn: (String) -> Void = { _ in }
  /// Where the line goes that skips the test, as a Lean model that can't start does (decision
  /// 179): nowhere unless the test keeps it, in proptastic's own tests.
  var skip: (String) -> Void = { _ in }

  /// Each report an issue of the running test, recorded at `origin`, where `forAll(…)` is: a
  /// failure of the XCTest case running, where one is, else a Swift Testing issue; each pass's
  /// line printed, each warning written to stderr, and a skip the test framework's own.
  static func issues(at origin: Origin) -> Reporting {
    let say = { (text: String) in
      if !recordedOnCase(text, at: origin) {
        let place = SourceLocation(
          fileID: origin.fileID, filePath: origin.filePath, line: origin.line, column: 1)
        Issue.record(Comment(rawValue: text), sourceLocation: place)
      }
    }
    return Reporting(
      say: say, tell: { line in print(line) },
      warn: { warning in FileHandle.standardError.write(Data((warning + "\n").utf8)) },
      skip: { line in ModelSkip.skip(line, at: origin) })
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
  /// The try running on this task, so a stateful test's steps can tell which issues are their own;
  /// one that checks nothing outside any try.
  @TaskLocal static var current = Tried {}

  private let body: () throws -> Void
  private let lock = NSLock()
  private var thrown: (any Error)?
  /// Each issue recorded, in order.
  private var issues: [Recorded] = []

  /// An issue recorded: what it said, and where, where Swift Testing knows, as the place a fault
  /// is matched by and as an event's location.
  private struct Recorded {
    let said: String
    let at: String?
    let location: ManifestProperty.Place?
  }

  init(_ body: @escaping () throws -> Void) {
    self.body = body
  }

  func run() {
    Tried.$current.withValue(self) {
      do { try body() } catch { lock.withLock { thrown = error } }
    }
  }

  /// Records `issue`, what it says followed by `adding`, where that's said.
  func record(_ issue: Issue, adding: String? = nil) {
    let said = [Valued.said(by: issue.kind)] + issue.comments.map(\.rawValue) + [adding]
    let at = issue.sourceLocation.map { at in "\(at.fileID):\(at.line):\(at.column)" }
    let location = issue.sourceLocation.map { at in
      ManifestProperty.Place(path: at.fileID, line: at.line)
    }
    record(said.compactMap { $0 }.joined(separator: "\n"), at: at, location: location)
  }

  /// Records an issue that says `said`, recorded at `place`, where that's known, and in the test's
  /// source at `location`, where that's known.
  func record(_ said: String, at place: String?, location: ManifestProperty.Place? = nil) {
    lock.withLock { issues.append(Recorded(said: said, at: place, location: location)) }
  }

  /// How many issues it has recorded so far.
  var recorded: Int { lock.withLock { issues.count } }

  /// Forgets the issues recorded after the first `count`: those of a step on threads taken again
  /// one at a time, as proptastic does alone.
  func forget(since count: Int) {
    lock.withLock { issues.removeSubrange(count...) }
  }

  /// The failure the issues recorded after the first `count` say, if any were.
  func fault(since count: Int) -> Fault? {
    lock.withLock { issued(since: count) }
  }

  /// Failed when a stateful test's run failed, recorded an issue, or threw anything but `assume`'s
  /// discard; a run's failure holds its steps, and an issue's own words win over the error
  /// `#require` throws beside it.
  var outcome: Outcome {
    lock.withLock {
      if let traced = thrown as? Traced { return .failed(traced.fault) }
      if let fault = issued(since: 0) { return .failed(fault) }
      guard let thrown else { return .passed }
      if thrown is Discarded { return .discarded }
      let type = String(reflecting: Swift.type(of: thrown))
      let message = String(describing: thrown)
      let key = (thrown as? Unfollowed)?.key
      return .failed(Fault(message: message, kind: .thrown(type: type), key: key))
    }
  }

  /// The failure the issues after the first `count` say, at the place of the first; the lock held.
  private func issued(since count: Int) -> Fault? {
    guard issues.count > count else { return nil }
    let since = issues[count...]
    return Fault(
      message: since.map(\.said).joined(separator: "\n"), kind: .issue(at: issues[count].at),
      location: issues[count].location)
  }
}
