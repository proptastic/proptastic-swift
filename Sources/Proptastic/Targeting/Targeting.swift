import Foundation
import Testing

/// Mixed into the run's seed for the targeted tries' own stream, so the random tries keep theirs:
/// Java's and Rust's constant.
let targetingKey: UInt64 = 0x7A26_E7ED_5EED

/// Scores this try, for the run to climb toward higher scores: `target(total)`, or
/// `target(basket.count, "items")` for one of several, each by its label (decision 62). From a
/// quarter of the way in, each try starts from the best-scoring ones so far, so a failure at the
/// far end of something you can measure, the costliest basket or the longest queue, can be found.
/// A try's score for a label is the most it said; a pass's event records each label's best.
/// Outside a property's try it does nothing. A score is a number: NaN fails the try.
///
/// ```swift
/// await forAll(lists(doubles().atLeast(0).atMost(100))).check { prices in
///   let total = prices.reduce(0, +)
///   target(total)
///   #expect(total <= 100 * Double(prices.count))
/// }
/// ```
public func target<Score: BinaryFloatingPoint>(
  _ score: Score, _ label: String = "", sourceLocation: SourceLocation = #_sourceLocation
) {
  let number = Double(score)
  guard !number.isNaN else {
    Issue.record("proptastic: target(…) needs a score, not NaN", sourceLocation: sourceLocation)
    return
  }
  Scores.current?.said(number, label)
}

/// Scores this try by a whole number, as `target(_:_:)` does a floating-point one, as near as a
/// `Double` holds it.
public func target<Score: BinaryInteger>(_ score: Score, _ label: String = "") {
  Scores.current?.said(Double(score), label)
}

/// The scores a try said, by label, each the most said for it, in the order first said. Shared
/// with the try's own task and any it starts, so a lock keeps it whole.
final class Scores: @unchecked Sendable {
  /// The scores of the try running in this task, if it's one the run counts.
  @TaskLocal static var current: Scores?

  private let lock = NSLock()
  private var said: [(label: String, score: Double)] = []

  /// Keeps `score` for `label`, if it's the most said for it.
  func said(_ score: Double, _ label: String) {
    lock.withLock {
      if let at = said.firstIndex(where: { kept in kept.label == label }) {
        said[at].score = max(said[at].score, score)
      } else {
        said.append((label, score))
      }
    }
  }

  /// What was said, in the order first said.
  var all: [(label: String, score: Double)] { lock.withLock { said } }
}

/// Each label's climb, in the order first scored, and the stream their steps come from (decision
/// 177). The steps come from Java's own stream, keyed on the run's seed, so the random tries draw
/// what they would without a target, and a seed climbs as it does in Java and Rust.
struct Targeting {
  private var climbs: [(label: String, climb: Climb)] = []
  private var random: Splittable
  private var turn = 0

  /// The climb of a run seeded with `seed`.
  init(seed: Seed) {
    random = Splittable(seed: seed.value ^ targetingKey)
  }

  /// Whether any try has scored, so there's something to climb from.
  var started: Bool { !climbs.isEmpty }

  /// Keeps each label's score of a try, if it's among that label's best so far, with the choices
  /// that drew it, which `drawn` gives.
  mutating func scored(_ scores: [(label: String, score: Double)], _ drawn: () -> [Choice]) {
    for (label, score) in scores {
      if let at = climbs.firstIndex(where: { kept in kept.label == label }) {
        climbs[at].climb.scored(score, drawn)
      } else {
        var climb = Climb()
        climb.scored(score, drawn)
        climbs.append((label, climb))
      }
    }
  }

  /// The best scores so far, by label, as a pass's event records them, in order of label.
  var bests: [(label: String, score: Double)] {
    climbs.map { kept in (kept.label, kept.climb.best) }.sorted { one, other in
      one.label.utf8.lexicographicallyPrecedes(other.label.utf8)
    }
  }

  /// The next try's choices: a step of a label's climb, the labels in turn. Only once a try has
  /// scored.
  mutating func next() -> [Choice] {
    let label = turn % climbs.count
    turn += 1
    return climbs[label].climb.next(&random)
  }
}
