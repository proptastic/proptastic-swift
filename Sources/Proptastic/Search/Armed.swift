import Foundation
import ProptasticProbes
import Synchronization

extension Search {
  /// Why a binary with no counters can't search, as `NOT-READY` says it.
  static let noCounters =
    "the test binary has no coverage counters: it was built without sanitizer coverage"

  /// Where an armed search reads its coverage and says its answers: the process's own, or, in
  /// proptastic's own tests, what a test makes by hand.
  struct Wiring: Sendable {
    /// The probes counting the modules named.
    var probes: @Sendable (Set<String>) -> any Probes
    /// Where answers go.
    var answers: @Sendable () -> any Answers
    /// Whether this is the first search taken: a process searches once.
    var first: @Sendable () -> Bool
    /// What watches the inputs for one that hangs, writing it in the directory given and ending
    /// the process past the limit given; none in proptastic's own tests of a search.
    var watched: @Sendable (URL, Duration) -> Watched? = { _, _ in nil }

    /// The process's sanitizer coverage, its stdout and stdin, and one search.
    static let process = Wiring(
      probes: { modules in SanitizerCoverage(covering: modules) }, answers: { Stdio() },
      first: { !taken.exchange(true, ordering: .relaxed) },
      watched: { dir, limit in
        Watched.process.watch(in: dir, limit: limit)
        return .process
      })

    /// Whether the process's search has been taken.
    private static let taken = Atomic(false)

    /// Where the searches started in this task read and answer.
    @TaskLocal static var current = Wiring.process
  }

  /// A search armed for one property: how it's planned, how many inputs it keeps, and where it
  /// answers.
  struct Armed {
    var plan: Plan
    /// The property's id.
    var property: String
    /// `PROPTASTIC_FUZZ_KEEP`.
    var keep: Int
    var answers: any Answers

    /// The search `arming` arms for the property whose files `kept` names, the test in `module`,
    /// under `settings`, an input that hangs written among those files: nil for another property,
    /// or once the process has searched.
    static func taken(
      _ arming: Arming?, for kept: Kept, in module: String, under settings: Settings
    ) -> Armed? {
      let wiring = Wiring.current
      let id = kept.line.id
      guard let arming, arming.property == id, wiring.first() else { return nil }
      let answers = wiring.answers()
      var plan = Plan(
        seed: (arming.seed ?? Seed(.random(in: .min ... .max))).value, budget: settings.budget,
        most: settings.tries, probes: wiring.probes(arming.covered(testing: module)))
      plan.watched = wiring.watched(kept.place.dir, arming.limit)
      plan.stopping = { answers.stopping }
      plan.progress = { progress in answers.say(["PROGRESS"] + progress.counts.map(String.init)) }
      return Armed(plan: plan, property: id, keep: settings.fuzzKeep, answers: answers)
    }

    /// Says whether it can search: `STARTED` and the edges loaded; else `NOT-READY` and why, and
    /// nil, so the property runs its tries as a round.
    func ready() -> Armed? {
      guard plan.probes.counters > 0 else {
        answers.say(["NOT-READY", Search.noCounters])
        return nil
      }
      answers.say(["STARTED", property, String(plan.probes.loaded)])
      return self
    }

    /// `ERROR`: the property `name` failed before its search, on a pinned example or its saved
    /// counterexample, with the first line of what it said.
    func failedBefore(_ name: String, _ said: String) {
      let first = said.prefix { !$0.isNewline }
      answers.say(["ERROR", "\(name) failed before its search: \(first)"])
    }

    /// `SEARCHED`: the search ran to its end and found nothing.
    func searched(_ progress: Progress) {
      let counts = [progress.tries, progress.valid, progress.kept, progress.edges, progress.loaded]
      answers.say(["SEARCHED"] + counts.map(String.init))
    }

    /// `FOUND`, the counterexample's id, `-` when none was saved, and the tries it took.
    func found(_ id: String?, tries: Int) {
      answers.say(["FOUND", id ?? "-", String(tries)])
    }
  }
}
