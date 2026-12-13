import Foundation
import Testing

/// Starts a property over one draw from each domain: `forAll(lists(integers()))`, or several,
/// `forAll(names, amounts)`, as many as Swift's parameter packs take.
public func forAll<each D: IntoDomain>(_ domain: repeat each D) -> Property<repeat (each D).Value> {
  var refusals: [String?] = []
  repeat refusals.append(refusal(of: each domain))
  return Property(refusal: refusals.lazy.compactMap { $0 }.first) { source in
    (repeat source.draw(each domain, in: .draw))
  }
}

/// One draw: the property the form above makes, spelled out for one domain so that a literal
/// pinned in the same chain, `forAll(digits).example(70)`, takes the domain's type. Through the
/// parameter pack alone, Swift 6.2 types the `70` as `Int` and refuses the chain.
public func forAll<D: IntoDomain>(_ domain: D) -> Property<D.Value> {
  Property(refusal: refusal(of: domain)) { source in source.draw(domain, in: .draw) }
}

/// A property: what it draws, and what it's set to do before `check` runs it. Each setting
/// returns a new property, so a chain reads top to bottom: what's drawn, what's pinned, what's
/// checked.
public struct Property<each Value> {
  let draw: (Source) -> (repeat each Value)
  /// Why a domain it draws from has no values, where the domain could say before drawing.
  let refusal: String?
  var tries: Int?
  var seed: Seed?
  var examples: [(repeat each Value)] = []

  init(refusal: String?, drawing draw: @escaping (Source) -> (repeat each Value)) {
    self.refusal = refusal
    self.draw = draw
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
    await check(reporting: .issues(at: sourceLocation), body)
  }

  /// `check`, its reports going through `reporting`.
  func check(reporting: Reporting, _ body: @escaping (repeat each Value) throws -> Void) async {
    if let refusal {
      reporting.say(refusal)
      return
    }
    let asked = Run.Asked(tries: tries, seed: seed)
    let environment = ProcessInfo.processInfo.environment
    let run = Run.starting(asked, in: .current, environment: environment, reporting: reporting)
    if let run, await examplesPass(run, body) {
      await triesPass(run, body)
    }
  }

  private func examplesPass(
    _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Bool {
    for index in examples.indices {
      let example = examples[index]
      if case .failed(let failed) = await run.attempt({ try body(repeat each example) }) {
        let header = "\(run.name) failed on example \(index + 1) of \(examples.count)"
        run.report(
          failed.message, header: header, key: "counterexample",
          counterexample: shown(repeat each example))
        return false
      }
    }
    return true
  }

  private func triesPass(_ run: Run, _ body: @escaping (repeat each Value) throws -> Void) async {
    var stream = SplitMix64(seed: streamSeed(run.seed, name: run.name))
    var count = Count()
    while count.tried < run.tries {
      let source = Source.random(stream.next())
      let input = draw(source)
      guard refusedNothing(source, run) else { return }
      let tried = await triedOnce(run, source) { try body(repeat each input) }
      switch tried {
      case .passed: count.tried += 1
      case .discarded(let by):
        count.discards[by, default: 0] += 1
        if count.discarded > run.tries * discardsPerTry {
          run.giveUp(count)
          return
        }
      case .failed(let failed):
        let found = Found(failed, of: source, shown: shown(repeat each input), on: count.tried + 1)
        report(run, await shrunk(found, run, body))
        return
      }
    }
  }

  /// Whether `source`'s draws were refused nothing; else it says why through `run`.
  private func refusedNothing(_ source: Source, _ run: Run) -> Bool {
    guard let refusal = source.refusal else { return true }
    run.reporting.say(refusal)
    return false
  }

  /// How one random try went: discarded by what rejected its input, if anything did, else run.
  private func triedOnce(_ run: Run, _ source: Source, _ body: @escaping () throws -> Void) async
    -> Ending
  {
    if let by = source.rejected {
      return .discarded(by: by)
    }
    switch await run.attempt(body) {
    case .passed: return .passed
    case .discarded: return .discarded(by: "assume")
    case .failed(let failed): return .failed(failed)
    }
  }

  /// The drawn values as the failure shows them, one draw after another.
  func shown(_ input: repeat each Value) -> String {
    var parts: [String] = []
    repeat parts.append(String(describing: each input))
    return parts.joined(separator: ", ")
  }
}

/// At most this many discarded tries per try asked for before the property gives up.
let discardsPerTry = 10

/// How a random try ended: what discarded one, by its name, or what a failing one said.
enum Ending {
  case passed
  case discarded(by: String)
  case failed(Failure)
}

/// How far the random tries have come.
struct Count {
  var tried = 0
  /// How many tries each cause discarded: `assume`, `a filter`.
  var discards: [String: Int] = [:]

  /// How many tries were discarded, by every cause.
  var discarded: Int { discards.values.reduce(0, +) }
}
