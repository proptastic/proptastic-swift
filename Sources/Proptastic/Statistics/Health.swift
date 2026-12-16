import Foundation

/// Health checks over a run's first 100 random draws, or all of them when it draws fewer, but not
/// under 20 (decision 46): whether its domains draw what the check can use, before the tries are
/// spent. Corpus entries, examples, every value and a `target`'s climbs aren't counted.
///
/// `filter`: more than 3 in 4 of those tries discarded, by a filter or an assumption, or more than
/// 3 in 4 of the values filters drew rejected. `large`: more than 1 in 4 draws taking over 10,000
/// choices. Each fails the run, as the same seed draws the same again. `slow`: drawing those
/// values, not checking them, took over a second; it only warns, on stderr, as the same draws take
/// longer on a busier machine. `.allow(name, reason)` says why one is fine, and it isn't made.
struct Health {
  /// The checks, by the names `.allow` takes.
  static let checks = ["filter", "large", "slow", "nondeterministic"]

  /// How many random draws the checks look at.
  static let window = 100

  /// The fewest draws judged, when a run draws fewer than the window.
  static let fewest = 20

  /// A draw of more choices than this is large.
  static let large = 10_000

  /// Drawing the window's values for longer than this is slow.
  static let slow = Duration.seconds(1)

  /// What to do about draws that are too large, or too slow, in Swift's words.
  static let bound = "bound the sizes: .ofSize(atMost: …), .ofLength(atMost: …) or averageSize(…)"

  /// The checks `.allow` said are fine, each with why.
  var allowed: [String: String] = [:]
  private var draws = 0
  private var discarded = 0
  private var largeDraws = 0
  private var drawing = Duration.zero
  private var filterDrew = 0
  private var filterRejected = 0
  private var judged = false

  /// Why `.allow` can't take `check`, if it isn't one of the checks.
  static func refusal(of check: String) -> String? {
    guard !checks.contains(check) else { return nil }
    return "proptastic: .allow(…) names a health check, one of filter, large, slow or "
      + "nondeterministic, not \(check)"
  }

  /// One random draw from `source`: how many choices it took, whether its try was discarded, and
  /// how long drawing it `took`. None once the checks are judged.
  mutating func count(_ source: Source, discarded wasDiscarded: Bool, took: Duration) {
    guard !judged else { return }
    draws += 1
    discarded += wasDiscarded ? 1 : 0
    largeDraws += source.drawn.count > Self.large ? 1 : 0
    drawing += took
    filterDrew += source.filtered.drew
    filterRejected += source.filtered.rejected
  }

  /// Whether the window is full, so the checks can be judged.
  var full: Bool { !judged && draws >= Self.window }

  /// Whether the checks still wait to be judged, past the fewest draws they're judged on.
  var waiting: Bool { !judged && draws >= Self.fewest }

  /// The checks failed, as facts, judged once.
  mutating func judge() -> [Fact] {
    judged = true
    var failed: [Fact] = []
    if allowed["filter"] == nil, let filter { failed.append(filter) }
    if largeDraws * 4 > draws, allowed["large"] == nil {
      let value =
        "\(grouped(largeDraws)) of the first \(grouped(draws)) draws took over "
        + "\(grouped(Self.large)) choices each, over 1 in 4"
      failed.append(Fact(key: "large", value: value))
    }
    return failed
  }

  /// More than 3 in 4 draws discarded, or more than 3 in 4 of the values filters drew rejected:
  /// either way, most of what's drawn is thrown away.
  private var filter: Fact? {
    if discarded * 4 > draws * 3 {
      let value =
        "\(grouped(discarded)) of the first \(grouped(draws)) tries were discarded, over 3 in 4"
      return Fact(key: "filter", value: value)
    }
    guard filterDrew >= Self.fewest, filterRejected * 4 > filterDrew * 3 else { return nil }
    let value =
      "filters rejected \(grouped(filterRejected)) of the \(grouped(filterDrew)) values they drew "
      + "in the first \(grouped(draws)) tries, over 3 in 4"
    return Fact(key: "filter", value: value)
  }

  /// The warning for a slow window, unless it's allowed, under `header`, with `facts`, the rerun
  /// line where there is one: how long drawing took, then what to do. Slow drawing is most often
  /// costly work in a `map`, `filter` or `flatMap`, which each try and each shrink candidate pays
  /// again, so that comes first, and bounding the sizes second (decision 46).
  func slow(_ header: String, facts: [Fact], width: Int) -> String? {
    guard drawing > Self.slow, allowed["slow"] == nil else { return nil }
    let (seconds, attoseconds) = drawing.components
    let took = Shares.onePlace(Double(seconds) + Double(attoseconds) / 1e18)
    let hints = [
      "slow: drawing the first \(grouped(draws)) tries' values took \(took) s, not counting the "
        + "checks",
      "look for costly work in map, filter or flatMap: do it once, outside the domain, or in the "
        + "check",
      "or " + Self.bound,
      "or say why it's fine: .allow(\"slow\", \"…\")",
    ]
    return block(header, facts: facts, warnings: hints, width: width)
  }

  /// The failure: a fact for each check `failed`, then `facts`, the rerun line where there is
  /// one, then what to do, under `header`.
  static func failure(_ header: String, failed: [Fact], facts: [Fact], width: Int) -> String {
    var hints = failed.map { fact in
      fact.key == "filter"
        ? "build values that meet the filter, in place of discarding the rest" : bound
    }
    hints.append("or say why it's fine: .allow(\"\(failed[0].key)\", \"…\")")
    return block(header, facts: failed + facts, warnings: hints, width: width)
  }
}
