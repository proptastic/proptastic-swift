/// The most runs shrinking spends on one failure, as Java's.
let shrinkBudget = 2_000

/// The longest run of choices deleted or zeroed as a run: an element of up to 8 choices goes in
/// one deletion. A draw's span longer than this goes as a span.
let longestRun = 8

/// How far below a choice stepping down looks for a value that fails.
let stepsDown: UInt64 = 8

/// What an item is, to gather or to sort: an element, an entry or a step, as the spans say.
let itemLabels: [Label] = [.element, .entry, .step]

/// Runs the property on a candidate's choices: what it drew if it failed the same way, nil if it
/// passed or failed otherwise.
typealias ShrinkTest = ([Choice]) async -> Typed?

/// What shrinking found, and how many times a candidate was kept on the way.
struct Shrunk {
  let choices: Typed
  let steps: Int
}

/// The smallest failing choices found from `start`, which fail the property, within `budget` runs
/// of `test`.
func shrink(_ start: Typed, budget: Int = shrinkBudget, _ test: @escaping ShrinkTest) async
  -> Shrunk
{
  let shrinker = Shrinker(start, budget: budget, test: test)
  await shrinker.run()
  return Shrunk(choices: shrinker.current, steps: shrinker.steps)
}

/// The shrinker: a failing try's choices made as small as they go while the property still fails
/// the same way, knowing nothing of the domains that read them but each choice's bound and each
/// draw's span. A port of Java's `Shrinker`, pass for pass, so every edition shrinks a failure to
/// the same input through the same candidates (decision 176, the contract's `shrinks.traces`).
///
/// A candidate is kept when the property still fails on it and the choices it drew are `simpler`.
/// The passes repeat until none makes progress or the budget is spent, and a candidate tried once
/// isn't run again, as it can't come out simpler than it did.
final class Shrinker {
  let test: ShrinkTest
  let budget: Int
  /// The best so far.
  var current: Typed
  /// Every candidate run so far: one that passed, or came out no simpler, would again.
  var tried: Set<[Choice]> = []
  /// Whether this shrinks from another's edges, so it doesn't do so again.
  let nested: Bool
  var runs = 0
  var steps = 0

  init(_ start: Typed, budget: Int, test: @escaping ShrinkTest, nested: Bool = false) {
    self.current = start
    self.budget = budget
    self.test = test
    self.nested = nested
  }

  /// Every pass, round after round, until a round makes no progress or the budget is spent.
  func run() async {
    var progress = true
    while progress {
      progress = await round()
      if !progress { progress = await lowerTogether() }
      if !progress { progress = await rarely() }
      if !progress { progress = await plainer() }
      if !progress { progress = await amongEdges() }
    }
  }

  /// One round of the passes every round runs, whether or not one before it made progress.
  private func round() async -> Bool {
    var progress = await deleteRuns()
    progress = await deleteLongSpans() || progress
    // Before the passes that cost runs for each item, so there are fewest of them.
    progress = await gatherEach() || progress
    progress = await zeroRuns() || progress
    progress = await zeroLongSpans() || progress
    progress = await sortItems() || progress
    progress = await lowerEach() || progress
    progress = await fillLater() || progress
    progress = await swapCloser() || progress
    // Java's and Rust's rounds end swapping each character past printable ASCII for as many `a`s
    // as its UTF-16 units or UTF-8 bytes. A Swift string's length counts scalars (E17), so that's
    // one `a`, the character's choice made 0, which `lowerEach` has tried by then: no pass needed.
    return progress
  }

  /// The dearest passes, and rarely needed: only once the others are stuck. The sparse probes come
  /// first, so stepping down starts from the nearest failing value they find.
  private func rarely() async -> Bool {
    var progress = await divideEach()
    progress = await scanEachUp() || progress
    progress = await stepEachDown() || progress
    progress = await lowerWideEach() || progress
    progress = await mergeElements() || progress
    progress = await lowerSizes() || progress
    return progress
  }

  var spent: Bool { runs >= budget }

  /// How many choices the best so far has.
  var count: Int { current.choices.count }

  func value(_ at: Int) -> UInt64 { current.choices[at].value }

  func bound(_ at: Int) -> UInt64 { current.choices[at].bound }

  /// Whether `candidate` fails, simpler than the best so far: then what it drew is the best. Not
  /// run once the budget is spent, and not run if it was tried before.
  func attempt(_ candidate: [Choice]) async -> Bool {
    if spent || tried.contains(candidate) { return false }
    tried.insert(candidate)
    runs += 1
    guard let drawn = await test(candidate), simpler(drawn, current) else { return false }
    current = drawn
    steps += 1
    return true
  }

  /// The best with the choice at `at` made `value`.
  func attempt(at: Int, _ value: UInt64) async -> Bool {
    await attempt(values: [(at, value)])
  }

  /// The best with each `(at, value)` written in, if each place is still in it.
  func attempt(values: [(at: Int, value: UInt64)]) async -> Bool {
    if values.contains(where: { pair in pair.at >= count }) { return false }
    var candidate = current.choices
    for (at, value) in values {
      candidate[at] = Choice(value: value, bound: candidate[at].bound)
    }
    return await attempt(candidate)
  }

  /// The best's edges each drawn by its domain's plain path, the same values: tried once the other
  /// passes are stuck, so an edge has shrunk among its kind, and taken, as no edge is simpler, so
  /// the passes go on from the plain choices to any smaller value that fails.
  private func plainer() async -> Bool {
    guard let plain = current.plain else { return false }
    return await attempt(plain)
  }

  /// The best's plain values that are edges each drawn as that edge, shrunk again from there with
  /// what's left of the budget, and taken if what that finds is simpler: so a value only an edge
  /// gives shrinks among the edges whether it was found plainly or as an edge.
  private func amongEdges() async -> Bool {
    guard let asEdges = current.asEdges, !nested, !spent else { return false }
    runs += 1
    guard let start = await test(asEdges) else { return false }
    let inner = Shrinker(start, budget: budget - runs, test: test, nested: true)
    await inner.run()
    runs += inner.runs
    guard simpler(inner.current, current) else { return false }
    current = inner.current
    steps += inner.steps + 1
    return true
  }
}

/// `choices` less the `count` from `at`.
func without(_ choices: [Choice], at: Int, count: Int) -> [Choice] {
  Array(choices[..<at] + choices[(at + count)...])
}
