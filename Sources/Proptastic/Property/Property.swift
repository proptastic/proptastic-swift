import Foundation
import Testing

/// Starts a property over one draw from each domain: `forAll(lists(integers()))`, or several,
/// `forAll(names, amounts)`, as many as Swift's parameter packs take.
///
/// ```swift
/// await forAll(lists(integers(Int.self)), integers(Int.self)).check { xs, x in
///   #expect((xs + [x]).count == xs.count + 1)
/// }
/// ```
public func forAll<each D: IntoDomain>(
  _ domain: repeat each D, fileID: String = #fileID, filePath: String = #filePath,
  line: Int = #line
) -> Property<repeat (each D).Value> {
  var refusals: [String?] = []
  var shapes: [String] = []
  var names: [String?] = []
  repeat refusals.append(refusal(of: each domain))
  repeat shapes.append(String(reflecting: type(of: each domain)))
  repeat names.append(name(of: each domain))
  let origin = Origin(fileID: fileID, filePath: filePath, line: line)
  var property = Property(refusal: refusals.lazy.compactMap { $0 }.first, at: origin) { apart in
    (repeat apart.next().draw(each domain, in: .draw))
  }
  property.names = names
  property.shape = shapes.joined(separator: ", ")
  return property
}

/// One draw: the property the form above makes, spelled out for one domain so that a literal
/// pinned in the same chain, `forAll(digits).example(70)`, takes the domain's type. Through the
/// parameter pack alone, Swift 6.2 types the `70` as `Int` and refuses the chain.
public func forAll<D: IntoDomain>(
  _ domain: D, fileID: String = #fileID, filePath: String = #filePath, line: Int = #line
) -> Property<D.Value> {
  let origin = Origin(fileID: fileID, filePath: filePath, line: line)
  var property = Property(refusal: refusal(of: domain), at: origin) { apart in
    apart.next().draw(domain, in: .draw)
  }
  property.names = [name(of: domain)]
  property.shape = String(reflecting: D.self)
  return property
}

/// A property: what it draws, and what it's set to do before `check` runs it. Each setting
/// returns a new property, so a chain reads top to bottom: what's drawn, what's pinned, what's
/// checked.
public struct Property<each Value> {
  /// Its draws, each from the source `Apart` gives it.
  let drawing: (Apart) -> (repeat each Value)
  /// Why it can't run: a domain it draws from has no values, where the domain could say before
  /// drawing, or a `.via(…)` with no example before it.
  var refusal: String?
  var tries: Int?
  /// The tries it makes when its chain doesn't say: 100, or a stateful test's (decision 185).
  var byDefault = triesByDefault
  var seed: Seed?
  var examples: [(repeat each Value)] = []
  /// Where each example came from, as `.via(…)` said it, by the example's index.
  var vias: [Int: String] = [:]
  /// Each draw's name, as `.named(…)` gave it, or nil.
  var names: [String?] = []
  /// Where its `forAll(…)` is called, which places its files and its failure.
  let origin: Origin
  /// Its domains' types, as the manifest's `domains` says them: changing a domain changes it,
  /// which marks the corpus's entries stale.
  var shape = ""
  /// Whether every value runs in place of random tries: `.exhaustively()`.
  var exhaustive = false
  /// Where its steps' runs end, when every state is visited in place of random tries:
  /// `.inEveryState { … }`.
  var places: Places?
  /// The most runs that may take to visit them, when `.limit(…)` says.
  var mostRuns: Int?
  /// The three-value examples, `.example(a, b, c)`, which only the laws take (decision 172).
  var trios: [Trio<(repeat each Value)>] = []
  /// Whether its draw is a stateful test's steps, which name their own failure.
  var stateful = false
  /// What a pass counts its tries as, which its event's `howSure` says: a stateful test's are
  /// runs.
  var unit = HowSure.Unit.tries
  /// The outcomes of the model it follows that `.unreachable(…)` says can't come up.
  var unreachable: [Unreachable] = []
  /// Its own name, as `.id(…)` gave it, which keys its corpus; nil without one.
  var own: String?
  /// The health checks `.allow(…)` says are fine for it, each with why (decision 46).
  var allowed: [String: String] = [:]

  init(
    refusal: String?, at origin: Origin, drawing: @escaping (Apart) -> (repeat each Value)
  ) {
    self.refusal = refusal
    self.origin = origin
    self.drawing = drawing
  }

  /// Its draws, every one from `source`, as a try draws them.
  func draw(_ source: Source) -> (repeat each Value) {
    drawing(Apart([source]))
  }

  /// How many random tries to make: 100 unless said. `PROPTASTIC_TRIES` wins over it.
  ///
  /// ```swift
  /// await forAll(integers(Int.self)).tries(1_000).check { number in
  ///   #expect(Int(String(number)) == number)
  /// }
  /// ```
  public func tries(_ count: Int) -> Self {
    var property = self
    property.tries = count
    return property
  }

  /// The seed the random tries are drawn from: a new one each run unless said. It wins over
  /// `PROPTASTIC_SEED`.
  ///
  /// ```swift
  /// await forAll(lists(booleans())).seed(0x5eed).check { flags in
  ///   #expect(flags.filter { $0 }.count <= flags.count)
  /// }
  /// ```
  public func seed(_ seed: UInt64) -> Self {
    var property = self
    property.seed = Seed(seed)
    return property
  }

  /// An input to check before any random try: it doesn't count toward the tries, and is never
  /// shrunk.
  ///
  /// ```swift
  /// await forAll(lists(integers(Int.self))).example([]).example([2, 1, 2]).check { xs in
  ///   #expect(xs.sorted().count == xs.count)
  /// }
  /// ```
  public func example(_ value: repeat each Value) -> Self {
    var property = self
    property.examples.append((repeat each value))
    return property
  }

  /// Each of `values` as an example, in order, as `.example(…)` pins one: the list a
  /// parameterised `@Test(arguments:)` reads too. Several draws pin tuples, `.examples([(0, 1)])`.
  ///
  /// ```swift
  /// let edges = [0, 1, -1, Int.max, Int.min]
  /// await forAll(integers(Int.self)).examples(edges).check { number in
  ///   #expect(Int(String(number)) == number)
  /// }
  /// ```
  public func examples(_ values: some Sequence<(repeat each Value)>) -> Self {
    var property = self
    property.examples.append(contentsOf: values)
    return property
  }

  /// Its own name, `.id("fields-round-trip")`: letters, digits, `.`, `_` and `-`. Its corpus is
  /// keyed on it, not the test's name, so renaming or moving the test keeps its entries.
  ///
  /// ```swift
  /// await forAll(strings()).id("utf8-round-trip").check { text in
  ///   #expect(String(decoding: Array(text.utf8), as: UTF8.self) == text)
  /// }
  /// ```
  public func id(_ name: String) -> Self {
    var property = self
    if let refused = idRefusal(name) {
      property.refusal = refusal ?? refused
    } else {
      property.own = name
    }
    return property
  }

  /// Says where the example before it came from, `.via("issue 123")`: shown if it fails.
  ///
  /// ```swift
  /// await forAll(strings()).example("\u{202e}").via("issue 123").check { text in
  ///   #expect(text.unicodeScalars.count >= text.count)
  /// }
  /// ```
  public func via(_ text: String) -> Self {
    var property = self
    if examples.isEmpty {
      property.refusal =
        refusal ?? "proptastic: .via(…) says where an example came from: put it after .example(…)"
    } else {
      property.vias[examples.count - 1] = text
    }
    return property
  }

  /// Runs the property now: the examples, then the random tries, each inside the running test. A
  /// try fails when `body` throws or records an issue (`#expect`, `#require`), and only the failure
  /// proptastic reports is recorded, at the line of `forAll(…)`. `check` is `async`: run it with
  /// `await` in an `async` test.
  ///
  /// Under XCTest, in an `async` test method, a try fails when `body` throws, or in a class that
  /// inherits `PropertyTestCase`, when an `XCTAssert…` fails; an `#expect` or `#require` there
  /// fails it too, saying to use an `XCTAssert…` or a throw, as XCTest would never see it.
  ///
  /// ```swift
  /// await forAll(strings()).check { text in
  ///   #expect(String(text.reversed().reversed()) == text)
  /// }
  /// ```
  public func check(_ body: @escaping (repeat each Value) throws -> Void) async {
    await check(reporting: .issues(at: origin), keeping: origin, launch: .current, body)
  }

  /// `check`, its reports going through `reporting`, its files kept by its package's `origin`;
  /// none without one, as proptastic's own tests leave none unless they ask. It reads its settings
  /// from `launch`, which in proptastic's own tests sets none unless they ask. A pass is held to
  /// the model it's `following`, if any. It runs on a thread of proptastic's own, never one of
  /// Swift's cooperative pool, as a try may block the thread it's on.
  func check(
    reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:],
    following: (any Floor)? = nil, _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    let asking = Asking(
      reporting: reporting, origin: origin, launch: launch, following: following)
    await onAHand { await checked(asking, body) }
  }

  /// How a check was asked for: where its reports go, its package's origin, how the test process
  /// was started, and the model it's following.
  private struct Asking {
    let reporting: Reporting
    let origin: Origin?
    let launch: Launch
    let following: (any Floor)?
  }

  /// `check(reporting:…)` as `asking` says, on the thread it's on: one of proptastic's own.
  private func checked(
    _ asking: Asking, _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    let reporting = asking.reporting
    let launch = asking.launch
    if let refusal {
      reporting.say(refusal)
      return
    }
    guard trios.isEmpty else {
      reporting.say(
        "an example of three values, .example(a, b, c), is for checkEquals() and checkOrdering(…): "
          + ".check(…) draws one, pinned as .example(a)")
      return
    }
    let asked = Run.Asked(tries: tries, byDefault: byDefault, seed: seed)
    guard let run = Run.starting(asked, in: .current, launch: launch, reporting: reporting)
    else { return }
    await WholeNumbers.$named.withValue(run.settings.namesNumbers) {
      await started(run, asking, body)
    }
  }

  /// `checked`, its `run` started.
  private func started(
    _ starting: Run, _ asking: Asking, _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    var run = starting
    let launch = asking.launch
    if let child = launch.environment[Children.variable] {
      return await ranAsChild(child, at: asking.origin, run, body)
    }
    run.kept = asking.origin.map { Kept(run, at: $0, shape: shape, own: own) }
    run.following = asking.following
    run.unit = unit
    if let token = run.settings.token { return await replayed(token, run, body) }
    guard await crashPasses(&run, launch.environment) else { return }
    await triesRun(run, body)
    run.watch?.finish()
  }

  /// Runs `run`'s tries: the examples, then the counterexample the last run saved, then the
  /// random tries, each only while those before it pass.
  private func triesRun(_ asked: Run, _ body: @escaping (repeat each Value) throws -> Void) async {
    var run = asked
    // First, so a property that fails on an example or its saved counterexample is re-keyed too.
    rekeyed(run)
    run.saved = run.kept?.saved()
    let armed: Search.Armed?
    do {
      armed = try run.armed()
    } catch {
      return run.reporting.say(error.description)
    }
    let before = armed.map(run.answering) ?? run
    guard await examplesPass(before, body) else { return }
    run.kept?.record()
    guard await savedPasses(before, body) else { return }
    await measured(run, body)
    if let armed, let kept = run.kept {
      await searched(armed, run, kept, body)
    } else {
      await triesPass(run, body)
    }
  }

  func examplesPass(
    _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Bool {
    for index in examples.indices {
      let example = examples[index]
      let trying = Trying.example(index + 1)
      if case .failed(let fault) = await run.attempt(trying, { try body(repeat each example) }) {
        let via = vias[index].map { text in " (via \(Escaping.quoted(text)))" } ?? ""
        let header = "\(run.shown) failed on example \(index + 1) of \(examples.count)\(via)"
        let input = Input(values: drawn(repeat each example), names: names)
        run.failed(Failure(fault, header: header, input: input), example: index + 1)
        return false
      }
    }
    return true
  }

  private func triesPass(_ run: Run, _ body: @escaping (repeat each Value) throws -> Void) async {
    guard var sources = sources(run) else { return }
    guard let tried = await tried(&sources, from: Count(), run, body),
      run.healthy(&sources.health, after: tried),
      let count = await covered(&sources, tried, run, body),
      await laterPasses(sources.ran, after: count.made, run, body)
    else { return }
    let ranOut = run.ranOut(count, sources)
    guard run.passed(count, sources, ranOut: ranOut) else { return }
    run.log(sources.ended(passing: count, ranOut: ranOut != nil), entries: sources.entries)
    // A pass its budget cut short tried fewer than it meant to: its budget's line says what ran.
    if ranOut == nil,
      let line = sources.states?.passed(run.shown) ?? passLine(run, count, every: sources.every)
    {
      run.tell(line)
    }
    run.passStatistics(count)
    // After the pass is said and written, so the tries run again change none of it.
    if ranOut == nil { await runAgain(sources.atRandom.kept, run, body) }
  }

  /// The tries after those `start` says were made, until one fails, the run gives up or a draw is
  /// refused, each of which is said, or they're made, or the budget runs out, which is read before
  /// each while one is left: how far they came, or nil.
  func tried(
    _ sources: inout Sources, from start: Count, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Count? {
    var count = start
    while sources.more(after: count), !run.outOfTime(after: count) || sources.breaks() {
      let source = sources.next(after: count, mayWalk: run.mayWalk)
      let (input, took) = timed { draw(source) }
      guard !run.refused(source) else { return nil }
      var attempt = Attempt(
        source: source, trying: sources.trying(after: count, run), took: took, count: count)
      let told = await climbing(&sources, run, &attempt) { try body(repeat each input) }
      count = attempt.count
      switch told {
      case .left: continue
      case .stopped: return nil
      case .went(.passed): sources.passed(&count, on: source)
      case .went(.discarded(let by)):
        guard run.goesOn(&count, discardedBy: by, of: sources.limit) else { return nil }
      case .went(.failed(let fault)):
        let found = run.ended(sources, failing: source, after: count)
        let caught = Caught(found: found, fault: fault, values: drawn(repeat each input))
        await failed(caught, after: sources.ran, run, body)
        return nil
      }
    }
    return count
  }

  /// How one try went, as `triedOnce` says, its scores kept for the `target` climbs and the
  /// labels it marked counted where it ran; or stopped, where it failed a health check, or its
  /// state was one the search over every state can't go on from, which was said. The
  /// attempt's count then has the runs it was past its first too.
  private func climbing(
    _ sources: inout Sources, _ run: Run, _ attempt: inout Attempt,
    _ body: @escaping () throws -> Void
  ) async -> Told {
    let scores = Scores()
    let marks = run.labels.marking()
    let ending = await Marks.$current.withValue(marks) {
      await triedOnce(run, attempt.source, attempt.trying, body, scoring: scores)
    }
    let visited = run.visited(&sources, attempt.source, ending, after: &attempt.count)
    if case .left = visited { return visited }
    run.labels.marked(marks, counts: ending.ran)
    if ending.ran { run.sizes.add(attempt.source.measured.drawn, names: names) }
    sources.targeting.scored(scores.all) { attempt.source.choices.choices }
    guard run.healthy(&sources.health, after: attempt, ending) else { return .stopped }
    return visited
  }

  /// How one random try went: discarded by what rejected its input, if anything did, else run as
  /// `trying`, what it said to `target` going to `scores`.
  func triedOnce(
    _ run: Run, _ source: Source, _ trying: Trying, _ body: @escaping () throws -> Void,
    scoring scores: Scores? = nil
  ) async -> Ending {
    if let by = source.rejected {
      return .discarded(by: by)
    }
    switch await run.attempt(trying, body, scoring: scores) {
    case .passed: return .passed
    case .discarded: return .discarded(by: source.rejected ?? "assume")
    case .failed(let fault): return .failed(fault)
    }
  }

  /// Each drawn value, one draw after another.
  func drawn(_ input: repeat each Value) -> [Any] {
    var parts: [Any] = []
    repeat parts.append(each input)
    return parts
  }

  /// `values`, a failing input `choices` draw, as its failure writes it: drawn again noting what
  /// `.writtenAs(…)` says of each value, so a form is asked only for a pin line (decision 95), and
  /// whether one is in a region's zone.
  func input(_ values: [Any], noting choices: Choices) -> Input {
    let source = Source.replay(choices)
    source.noting = true
    _ = draw(source)
    return Input(
      values: values, names: names, notes: source.notes,
      tzdb: source.drewRegionZone ? tzdb : nil)
  }
}

/// At most this many discarded tries per try asked for before the property gives up.
let discardsPerTry = 10

/// A random try about to run: the source it draws from, and how a trap would name it.
struct Attempt {
  let source: Source
  let trying: Trying
  /// How long drawing its values took.
  let took: Duration
  /// The tries made before it.
  var count: Count
}

/// How a random try ended: what discarded one, by its name, or what a failing one said.
enum Ending {
  case passed
  case discarded(by: String)
  case failed(Fault)

  /// Whether the try ran, as the run counts it: it wasn't discarded.
  var ran: Bool {
    if case .discarded = self { return false }
    return true
  }
}

/// How far the random tries have come.
struct Count {
  var tried = 0
  /// How many tries each cause discarded: `assume`, `a filter`.
  var discards: [String: Int] = [:]

  /// How many tries were discarded, by every cause.
  var discarded: Int { discards.values.reduce(0, +) }

  /// The tries that passed, and those discarded.
  var made: TriesMade { TriesMade(tries: tried, discarded: discarded) }

  /// Counts a try discarded `by` a cause: whether the run goes on, as it does until more than
  /// `discardsPerTry` were discarded for each of the `tries` asked for.
  mutating func discard(by cause: String, of tries: Int) -> Bool {
    discards[cause, default: 0] += 1
    return discarded <= tries * discardsPerTry
  }
}

/// How many tries passed, and how many were discarded, when a run ended.
struct TriesMade: Equatable {
  var tries: Int
  var discarded: Int
}

/// The characters an id is made of, as a directory's name is.
private let idCharacters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")

/// Why `name` isn't an id, which is letters, digits, `.`, `_` and `-`; nil when it is one.
func idRefusal(_ name: String) -> String? {
  if !name.isEmpty && name.allSatisfy(idCharacters.contains) { return nil }
  return "proptastic: .id(\(Escaping.quoted(name))) isn't an id, which is letters, digits, "
    + "'.', '_' and '-', as a directory's name is"
}
