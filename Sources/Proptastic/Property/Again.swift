import Foundation

/// How many tries, and how many shrink candidates, `nondeterministic` runs again at most
/// (decision 160).
let runAgainAtMost = 10

/// Up to 10 places spread evenly over `among`, each in the middle of its share.
func spread(_ among: Int) -> [Int] {
  let count = min(among, runAgainAtMost)
  return (0..<count).map { at in (2 * at + 1) * among / (2 * count) }
}

/// Some of what's added, spread evenly over it: every other of those kept goes each time there
/// are 2,000, so a run of millions of tries holds no more than one of two thousand does. Java,
/// Rust and C# keep the same ones.
struct Spaced<Element> {
  private static var most: Int { 2_000 }
  /// Those kept, in the order they were added.
  private(set) var kept: [Element] = []
  private var added = 0
  /// How many are added before the next that's kept.
  private var due = 0
  /// One in how many is kept.
  private var every = 1

  mutating func add(_ next: Element) {
    if added == due {
      kept.append(next)
      due += every
    }
    added += 1
    guard kept.count == Self.most else { return }
    kept = stride(from: 0, to: kept.count, by: 2).map { place in kept[place] }
    every *= 2
  }
}

/// How two runs of the same choices differ, `first` and `then` each the failure, if it failed:
/// nil when both passed, or both failed the same way (E29).
func differs(_ first: Fault?, _ then: Fault?) -> String? {
  switch (first, then) {
  case (nil, nil): nil
  case (nil, .some): "passed, then failed"
  case (.some, nil): "failed, then passed"
  case (.some(let one), .some(let other)): one.same(other) ? nil : "failed, then failed otherwise"
  }
}

/// The shrink candidates `nondeterministic` runs again: every 10th, up to 10, until one runs
/// differently. Shared with the shrinker's test, so a lock keeps it whole.
final class RunTwice: @unchecked Sendable {
  private let lock = NSLock()
  private var ran = 0
  private var warned = false

  /// Counts a candidate run: whether it's one to run again.
  func due() -> Bool {
    lock.withLock {
      ran += 1
      return !warned && ran % runAgainAtMost == 0 && ran <= runAgainAtMost * runAgainAtMost
    }
  }

  /// That one ran differently: whether it's the first, the one warned of.
  func differed() -> Bool {
    lock.withLock {
      defer { warned = true }
      return !warned
    }
  }
}

extension Run {
  /// Warns on stderr that the property ran differently from the same choices, `what` saying how
  /// (decision 160). Its outcome stands.
  func ranDifferently(_ what: String) {
    var facts: [Fact] = []
    if let line = rerun(from: seed) { facts.append(Fact(key: "rerun", value: line)) }
    let hints = [
      "nondeterministic: " + what,
      "look for a Dictionary's or Set's order, the clock, threads of its own, or state an earlier "
        + "try left",
      "or say why it's fine: .allow(\"nondeterministic\", \"…\")",
    ]
    let header = "proptastic: \(shown) ran differently from the same choices (seed \(seed))"
    reporting.warn(block(header, facts: facts, warnings: hints, width: width))
  }
}

extension Property {
  /// Whether `nondeterministic` checks `run`: unless it's allowed, or the run follows a model,
  /// whose outcomes a try run again would count twice.
  func checksAgain(_ run: Run) -> Bool {
    allowed["nondeterministic"] == nil && run.following == nil
  }

  /// `nondeterministic` after a pass: up to 10 of the random tries that `passed`, spread evenly
  /// over them, run again from their own choices; the first that fails then is warned of, and the
  /// run passes as it did (decision 160).
  func runAgain(_ passed: [Found], _ run: Run, _ body: @escaping (repeat each Value) throws -> Void)
    async
  {
    guard checksAgain(run) else { return }
    for at in spread(passed.count) {
      let found = passed[at]
      let source = Source.replay(found.choices)
      let input = draw(source)
      let ending = await triedOnce(run, source, .choices(found.choices)) {
        try body(repeat each input)
      }
      if case .failed = ending {
        let what =
          "try \(grouped(found.tries)) passed, then failed when run again from the same choices"
        return run.ranDifferently(what)
      }
    }
  }

  /// The shrinker's test of a candidate for `caught`: what it drew, and whether it fails the same
  /// way; every 10th, up to 10, run twice where `nondeterministic` checks, the first to do
  /// something else the second time warned of.
  func candidateTest(
    _ caught: Caught, _ run: Run, _ body: @escaping (repeat each Value) throws -> Void
  ) -> ShrinkTest {
    let candidates = RunTwice()
    let checks = checksAgain(run)
    return .replaying { source in
      let (drew, tried) = await tried(source(), run, body)
      if checks, candidates.due() {
        let again = await self.tried(source(), run, body).trial
        if let what = differs(tried?.fault, again?.fault), candidates.differed() {
          run.ranDifferently(
            "a candidate while shrinking \(what) when run again from the same choices")
        }
      }
      guard let tried, tried.fault.same(caught.fault) else { return .passed(drew) }
      return .failed(tried.drawn)
    }
  }
}
