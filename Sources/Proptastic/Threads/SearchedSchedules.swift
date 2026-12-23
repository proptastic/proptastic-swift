import Synchronization

/// One run's search: every schedule with up to `bound` preemptions, `schedules` of them; no bound
/// for a run that finished none, whose first schedules are all it ran.
struct Bound: Equatable, Sendable {
  var bound: Int?
  var schedules: Int
}

/// What the runs of a pass of steps on threads searched (decision 40), and what the pass claims
/// of it: `passed on 2 threads, 100 runs (every schedule with up to 2 preemptions: 4,812) · no
/// deadlock · each fits an order of its steps, one at a time`, then how sure it is of runs drawn
/// as these were, word for word as the Java and Rust editions print it. The runs are played on
/// proptastic's own thread, one after another, so a lock only keeps the count whole.
final class Searched: Sendable {
  private let runs = Mutex<[Bound]>([])
  /// The threads each run was played on.
  let count: Int
  /// The invariants the state the threads left held, by name.
  let invariants: [String]
  /// Whether its steps followed a model (decision 209).
  let followed: Bool

  /// A pass's search of runs on `count` threads, whose steps hold `invariants`, and which
  /// `followed` a model or not.
  init(on count: Int, holding invariants: [String], followed: Bool = false) {
    self.count = count
    self.invariants = invariants
    self.followed = followed
  }

  /// One run's search.
  func add(_ run: Bound) {
    runs.withLock { runs in runs.append(run) }
  }

  /// `every schedule with up to 2 preemptions: 4,812`, or where some runs were cut short, `every
  /// schedule with up to 2 preemptions on 97 runs, up to 1 on 3 runs: 7,700`.
  var bounds: String {
    let runs = self.runs.withLock { runs in runs }
    var byBound: [Int?: Int] = [:]
    for run in runs { byBound[run.bound, default: 0] += 1 }
    let schedules = runs.reduce(0) { sum, run in sum + run.schedules }
    let only = byBound.count == 1
    // The most preemptions first, then the runs that finished no bound.
    let order: [Int?] = (0...mostPreemptions).reversed() + [nil]
    let present = order.filter { bound in byBound[bound] != nil }
    let parts = present.enumerated().map { index, bound in
      part(bound, runs: only ? nil : byBound[bound], first: index == 0)
    }
    return parts.joined(separator: ", ") + ": " + grouped(schedules)
  }

  /// How many runs it searched.
  var ran: Int { runs.withLock { runs in runs.count } }

  /// One bound's share of the runs, `runs` of them where not every run had it, worded as the
  /// first part or a later one.
  private func part(_ bound: Int?, runs: Int?, first: Bool) -> String {
    let onRuns = runs.map { runs in " on " + counted(runs, "run", "runs") } ?? ""
    guard let bound else { return "the first \(grouped(mostSchedules)) schedules\(onRuns)" }
    let preemptions = bound == 1 ? "preemption" : "preemptions"
    return first
      ? "every schedule with up to \(bound) \(preemptions)\(onRuns)" : "up to \(bound)\(onRuns)"
  }
}

extension Searched: Floor {
  /// `passed on 2 threads, 100 runs (…) · no deadlock · held "never overdrawn" · each fits an
  /// order of its steps, one at a time`, then how sure the `random` runs it passed make it, in its
  /// long form when `explain`.
  func claim(random: Int, pointed: Pointed, explain: Bool) -> String {
    var checks = ["no deadlock"]
    if !invariants.isEmpty {
      let held = invariants.map { name in Escaping.quoted(name) }
      checks.append("held " + held.joined(separator: ", "))
    }
    let onBoth = followed ? ", on the code and on the model" : ""
    checks.append("each fits an order of its steps, one at a time" + onBoth)
    let claim =
      "passed on \(counted(count, "thread", "threads")), \(counted(ran, "run", "runs")) "
      + "(\(bounds)) · " + checks.joined(separator: " · ")
    return claim + HowSure.told(random, of: .threadedRuns, pointed: pointed, explain: explain)
  }

  /// Never: a pass searched what it says it did.
  func floor(seed: Seed, rerun: String?) -> String? { nil }

  /// Nothing more than any pass's event says.
  var said: [(String, JSON)] { [] }
}
