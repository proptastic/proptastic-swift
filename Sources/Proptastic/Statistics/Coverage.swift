import Foundation

/// Whether the tries held each label `require` asked for often enough (decision 107, amending 45):
/// a sequential test that calls a share enough or too rare only when the tries make it sure, and
/// otherwise says it can't tell, as Java's `Coverage` and Rust's `coverage` do.
///
/// **The band.** `require(10, …)` asks for 10% of tries. A share drawn at exactly 10% would look
/// short half the time by chance alone, so the test has a tolerance: the threshold is nine tenths
/// of the share asked, 9% here. A label is too rare only when the tries make sure its share is
/// below the threshold, and enough only when they make sure it's at or above it.
///
/// **How sure.** After `n` tries a label held `k` times, a share `q = k/n`. If the true share were
/// `t`, the chance of a count as far from `t·n` as `k`, or farther, is at most `exp(-n·D(q‖t))`,
/// `D` the relative entropy of the two shares: the Chernoff–Hoeffding bound, which holds for every
/// `n`. A call is made when that chance is at most the level.
///
/// **Looks, and the cap.** The run judges after the tries asked for, and while a label is unsure
/// draws as many again, doubling up to 64 times the tries: at most 7 looks, each at the level
/// `certainty / 7`, so by the union bound a label is wrongly called at most the certainty of the
/// time in a run. A label once called enough stays so. Still unsure at the cap, it is incomplete:
/// never a silent pass.
enum Coverage {
  /// The threshold, as a share of the share asked: a tenth below it is still fine.
  static let tolerance = 0.9

  /// At most this many times the tries asked for, drawn while a share is unsure.
  static let more = 64

  /// The most times a run judges: after the tries, then each doubling up to `more`.
  static let looks = Double(more.trailingZeroBitCount + 1)

  /// A lean wrong more often than this is no lean.
  static let even = 0.5

  /// The `!` line under a label too rare: how to draw it more often, or, for one input known to
  /// be that case, an example, which runs every time. Never a seed: it pins one run's draws, and
  /// silently stops reaching the case once any domain changes.
  static let hint = """
    draw it more often: weighted(…), .edges(…), averageSize(…) or a domain of its own
    or check one input you know every run: .example(…), in place of require
    """

  /// The `!` line under an incomplete label: what settles it.
  static let settle = """
    more tries settle it, .tries(…), and so does drawing it more often: weighted(…), .edges(…),
    averageSize(…), or a share asked for that the tries clear
    """

  /// The `!` line when an incomplete label passes: how to fail on it.
  static let toFail = "PROPTASTIC_INCOMPLETE=fail fails the property on it, as for CI"

  /// Whether a label's share is told: too rare, enough, or not yet.
  enum Standing {
    case enough, tooRare, unsure
  }

  /// Which way an unsure label leans, its raw value as an event says it.
  enum Leans: String {
    case tooRare, enough, neither
  }

  /// `"a full basket" in 3 of 1,600 tries (0.188%), needs 10%`: a label's count, as a failure or
  /// an incomplete pass says it.
  static func told(_ label: String, held: Int, tries: Int, asked: Double) -> String {
    "\"\(label)\" in \(grouped(held)) of \(grouped(tries)) tries "
      + "(\(Shares.exact(Double(held) / Double(tries)))%), needs \(Shares.exact(asked / 100))%"
  }

  /// `held` of `tries` against `share` asked, at one look of a run whose calls are each wrong at
  /// most `certainty` of the time.
  static func standing(held: Int, tries: Int, share: Double, certainty: Double) -> Standing {
    let threshold = tolerance * share
    if chance(held: held, tries: tries, threshold: threshold) > certainty / looks {
      return .unsure
    }
    return Double(held) < threshold * Double(tries) ? .tooRare : .enough
  }

  /// The most chance that a true share on the far side of `threshold` gives a count as far to this
  /// side as `held` of `tries`: `exp(-n·D(q‖t))`, Chernoff–Hoeffding's bound; 1 at the threshold.
  static func chance(held: Int, tries: Int, threshold: Double) -> Double {
    exp(-Double(tries) * divergence(Double(held) / Double(tries), threshold))
  }

  /// The relative entropy `D(q‖t)` of a share `q` from `t`, in nats.
  static func divergence(_ observed: Double, _ threshold: Double) -> Double {
    part(observed, threshold) + part(1 - observed, 1 - threshold)
  }

  /// `a·ln(a/b)`, 0 when `a` is.
  private static func part(_ share: Double, _ against: Double) -> Double {
    share == 0 ? 0 : share * log(share / against)
  }
}

/// A label the tries can't yet tell: its count, what was asked, which way it leans, and `chance`,
/// the most the lean could be wrong, as the run's certainty counts it.
struct Unsure: Equatable {
  var label: String
  var held: Int
  var tries: Int
  var asked: Double
  var leansShort: Bool
  var chance: Double

  /// A label `held` of `tries` against `asked` percent, unsure: which way it leans, and the chance
  /// the lean is wrong over all the run's looks.
  init(_ label: String, held: Int, tries: Int, asked: Double) {
    let threshold = Coverage.tolerance * asked / 100
    self.label = label
    self.held = held
    self.tries = tries
    self.asked = asked
    leansShort = Double(held) < threshold * Double(tries)
    chance = min(
      Coverage.looks * Coverage.chance(held: held, tries: tries, threshold: threshold), 1)
  }

  /// Which way it leans: neither past even odds.
  var leans: Coverage.Leans {
    chance > Coverage.even ? .neither : leansShort ? .tooRare : .enough
  }

  /// `too rare, wrong at most 1 time in 2,100; a call needs 1 in 1,000,000,000`: which way it
  /// leans, and how sure the tries got of it.
  func leaning(certainty: Double) -> String {
    let needs = "a call needs 1 in \(Shares.times(certainty))"
    let wrong = "wrong at most 1 time in \(Shares.times(chance)); \(needs)"
    switch leans {
    case .tooRare: return "too rare, " + wrong
    case .enough: return "enough, " + wrong
    case .neither: return "neither way yet; " + needs
    }
  }

  /// Its facts: what it held, and which way it leans.
  func facts(certainty: Double) -> [Fact] {
    [
      Fact(key: "incomplete", value: Coverage.told(label, held: held, tries: tries, asked: asked)),
      Fact(key: "leaning", value: leaning(certainty: certainty)),
    ]
  }

  /// It as a pass's event records it, under `incomplete`.
  func recorded(certainty: Double) -> JSON {
    .object([
      ("label", .string(label)), ("held", .number(held)), ("tries", .number(tries)),
      ("needs", .decimal(asked)), ("leans", .string(leans.rawValue)), ("chance", .decimal(chance)),
      ("certainty", .decimal(certainty)),
    ])
  }
}

/// What the tries say of the labels asked for: those surely too rare, and those still unsure.
struct Verdict: Equatable {
  var tooRare: [String] = []
  var unsure: [Unsure] = []
}

/// One run's judging: how sure a call must be, whether the tries were every value the draws can
/// take, and the labels already called enough, which stay so.
struct Judge {
  let certainty: Double
  /// Whether the tries are every value the draws can take: a share below what was asked is then
  /// too rare, with no bound, as nothing was sampled (decision 47).
  let exact: Bool
  private var enough: Set<String> = []

  init(certainty: Double, exact: Bool) {
    self.certainty = certainty
    self.exact = exact
  }

  /// Each label `labels` asks for, judged on its count in `tries`.
  mutating func look(_ labels: Labels, tries: Int) -> Verdict {
    var verdict = Verdict()
    guard tries > 0 else { return verdict }
    for (label, asked) in labels.required where !enough.contains(label) {
      let held = labels.count(label)
      switch standing(held: held, tries: tries, share: asked / 100) {
      case .enough: enough.insert(label)
      case .tooRare: verdict.tooRare.append(label)
      case .unsure: verdict.unsure.append(Unsure(label, held: held, tries: tries, asked: asked))
      }
    }
    return verdict
  }

  /// `held` of `tries` against `share` asked: exactly, over every value, else at one look.
  private func standing(held: Int, tries: Int, share: Double) -> Coverage.Standing {
    guard exact else {
      return Coverage.standing(held: held, tries: tries, share: share, certainty: certainty)
    }
    return Double(held) / Double(tries) < share ? .tooRare : .enough
  }
}
