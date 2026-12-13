import Foundation
import Testing

/// Starts a property over one draw from each domain: `forAll(lists(integers()))`, or several,
/// `forAll(names, amounts)`, as many as Swift's parameter packs take.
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
  var property = Property(refusal: refusals.lazy.compactMap { $0 }.first) { apart in
    (repeat apart.next().draw(each domain, in: .draw))
  }
  property.names = names
  property.origin = Origin(fileID: fileID, filePath: filePath, line: line)
  property.shape = shapes.joined(separator: ", ")
  return property
}

/// One draw: the property the form above makes, spelled out for one domain so that a literal
/// pinned in the same chain, `forAll(digits).example(70)`, takes the domain's type. Through the
/// parameter pack alone, Swift 6.2 types the `70` as `Int` and refuses the chain.
public func forAll<D: IntoDomain>(
  _ domain: D, fileID: String = #fileID, filePath: String = #filePath, line: Int = #line
) -> Property<D.Value> {
  var property = Property(refusal: refusal(of: domain)) { apart in
    apart.next().draw(domain, in: .draw)
  }
  property.names = [name(of: domain)]
  property.origin = Origin(fileID: fileID, filePath: filePath, line: line)
  property.shape = String(reflecting: D.self)
  return property
}

/// A property: what it draws, and what it's set to do before `check` runs it. Each setting
/// returns a new property, so a chain reads top to bottom: what's drawn, what's pinned, what's
/// checked.
public struct Property<each Value> {
  /// Its draws, each from the source `Apart` gives it.
  let drawing: (Apart) -> (repeat each Value)
  /// Why a domain it draws from has no values, where the domain could say before drawing.
  let refusal: String?
  var tries: Int?
  var seed: Seed?
  var examples: [(repeat each Value)] = []
  /// Each draw's name, as `.named(…)` gave it, or nil.
  var names: [String?] = []
  /// Where its `forAll(…)` is called, which places its files.
  var origin: Origin?
  /// Its domains' types, as the manifest's `domains` says them: changing a domain changes it,
  /// which marks the corpus's entries stale.
  var shape = ""
  /// Whether every value runs in place of random tries: `.exhaustively()`.
  var exhaustive = false
  /// The three-value examples, `.example(a, b, c)`, which only the laws take (decision 172).
  var trios: [Trio<(repeat each Value)>] = []

  init(refusal: String?, drawing: @escaping (Apart) -> (repeat each Value)) {
    self.refusal = refusal
    self.drawing = drawing
  }

  /// Its draws, every one from `source`, as a try draws them.
  func draw(_ source: Source) -> (repeat each Value) {
    drawing(Apart([source]))
  }

  /// How many random tries to make: 100 unless said. `PROPTASTIC_TRIES` wins over it.
  public func tries(_ count: Int) -> Self {
    var property = self
    property.tries = count
    return property
  }

  /// The seed the random tries are drawn from: a new one each run unless said. It wins over
  /// `PROPTASTIC_SEED` (decision 11).
  public func seed(_ seed: UInt64) -> Self {
    var property = self
    property.seed = Seed(seed)
    return property
  }

  /// An input to check before any random try: it doesn't count toward the tries, and is never
  /// shrunk.
  public func example(_ value: repeat each Value) -> Self {
    var property = self
    property.examples.append((repeat each value))
    return property
  }

  /// Runs the property now: the examples, then the random tries, each inside the running test. A
  /// try fails when `body` throws or records an issue (`#expect`, `#require`), and only the
  /// failure proptastic reports is recorded, at this line. `check` is `async` (S6): run it with
  /// `await` in an `async` test.
  public func check(
    sourceLocation: SourceLocation = #_sourceLocation,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async {
    await check(reporting: .issues(at: sourceLocation), keeping: origin, launch: .current, body)
  }

  /// `check`, its reports going through `reporting`, its files kept by its package's `origin`;
  /// none without one, as proptastic's own tests leave none unless they ask. It reads its settings
  /// from `launch`, which in proptastic's own tests sets none unless they ask.
  func check(
    reporting: Reporting, keeping origin: Origin? = nil, launch: Launch = [:],
    _ body: @escaping (repeat each Value) throws -> Void
  ) async {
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
    let asked = Run.Asked(tries: tries, seed: seed)
    guard
      var run = Run.starting(asked, in: .current, launch: launch, reporting: reporting)
    else { return }
    run.kept = origin.map { Kept(run, at: $0, shape: shape) }
    if await examplesPass(run, body) {
      run.kept?.record()
      if await savedPasses(run, body) { await triesPass(run, body) }
    }
  }

  private func examplesPass(
    _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Bool {
    for index in examples.indices {
      let example = examples[index]
      if case .failed(let fault) = await run.attempt({ try body(repeat each example) }) {
        let header = "\(run.name) failed on example \(index + 1) of \(examples.count)"
        let input = Input(values: drawn(repeat each example), names: names)
        run.failed(
          Failure(message: fault.message, header: header, input: input), example: index + 1)
        return false
      }
    }
    return true
  }

  private func triesPass(_ run: Run, _ body: @escaping (repeat each Value) throws -> Void) async {
    var every: [Choices]?
    if exhaustive {
      every = self.every(most: mostValues)
      guard every != nil else {
        run.reporting.say(tooManyValues(run.name))
        return
      }
    }
    var sources = Sources(run, every: every)
    guard let count = await tried(&sources, run, body) else { return }
    run.passed(count, corpus: sources.fromCorpus(after: count), targets: sources.targeting.bests)
    if let line = passLine(run, count, every: every) { run.tell(line) }
  }

  /// The tries, until one fails, the run gives up or a draw is refused, each of which is said:
  /// how far they came, or nil.
  private func tried(
    _ sources: inout Sources, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Count? {
    var count = Count()
    while count.tried < sources.limit, let source = sources.next(after: count) {
      let input = draw(source)
      if let refusal = source.refusal {
        run.reporting.say(refusal)
        return nil
      }
      switch await climbing(&sources.targeting, run, source, { try body(repeat each input) }) {
      case .passed: count.tried += 1
      case .discarded(let by):
        count.discards[by, default: 0] += 1
        if count.discarded > sources.limit * discardsPerTry {
          run.giveUp(count)
          return nil
        }
      case .failed(let fault):
        let found = sources.found(after: count, on: source)
        await failed(
          Caught(found: found, fault: fault, values: drawn(repeat each input)), run, body)
        return nil
      }
    }
    return count
  }

  /// How one try went, as `triedOnce` says, its scores kept for `targeting`'s climbs.
  private func climbing(
    _ targeting: inout Targeting, _ run: Run, _ source: Source, _ body: @escaping () throws -> Void
  ) async -> Ending {
    let scores = Scores()
    let ending = await triedOnce(run, source, body, scoring: scores)
    targeting.scored(scores.all) { source.choices.choices }
    return ending
  }

  /// How one random try went: discarded by what rejected its input, if anything did, else run.
  func triedOnce(
    _ run: Run, _ source: Source, _ body: @escaping () throws -> Void, scoring scores: Scores? = nil
  ) async -> Ending {
    if let by = source.rejected {
      return .discarded(by: by)
    }
    switch await run.attempt(body, scoring: scores) {
    case .passed: return .passed
    case .discarded: return .discarded(by: "assume")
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
  /// `.writtenAs(…)` says of each value, so a form is asked only for a pin line (decision 95).
  func input(_ values: [Any], noting choices: Choices) -> Input {
    let source = Source.replay(choices)
    source.noting = true
    _ = draw(source)
    return Input(values: values, names: names, notes: source.notes)
  }
}

/// At most this many discarded tries per try asked for before the property gives up.
let discardsPerTry = 10

/// How a random try ended: what discarded one, by its name, or what a failing one said.
enum Ending {
  case passed
  case discarded(by: String)
  case failed(Fault)
}

/// How far the random tries have come.
struct Count {
  var tried = 0
  /// How many tries each cause discarded: `assume`, `a filter`.
  var discards: [String: Int] = [:]

  /// How many tries were discarded, by every cause.
  var discarded: Int { discards.values.reduce(0, +) }
}
