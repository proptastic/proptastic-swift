import Foundation

/// `PROPTASTIC_BUDGET` as a run's tries take it (decision 131): before each try, a budget the run
/// is past stops it, and it's judged on the tries it made.
enum Budget {
  /// Whether `elapsed` is past `budget`, as Java's deadline and Rust's are: not at it; never
  /// without one.
  static func spent(_ budget: Duration?, after elapsed: Duration) -> Bool {
    budget.map { budget in elapsed > budget } ?? false
  }

  /// A budget as said: whole seconds, `2s`, else milliseconds, `500ms`, as Java and Rust say it.
  static func said(_ budget: Duration) -> String {
    let (seconds, attoseconds) = budget.components
    let milliseconds = seconds * 1_000 + attoseconds / 1_000_000_000_000_000
    return milliseconds % 1_000 == 0 ? "\(milliseconds / 1_000)s" : "\(milliseconds)ms"
  }
}

/// How long a run has taken, as its budget reads it: from the continuous clock, or from what a
/// test stands in for it, so no test waits on the wall clock.
struct Stopwatch: Sendable {
  /// Starts timing, giving how long it has been since.
  let start: @Sendable () -> @Sendable () -> Duration

  /// The continuous clock's.
  static let continuous = Stopwatch {
    let started = ContinuousClock.now
    return { started.duration(to: .now) }
  }

  /// The stopwatch a run starts.
  @TaskLocal static var current = continuous

  /// The stopwatch each random draw starts, for the `slow` health check.
  @TaskLocal static var drawing = continuous
}

/// Where a run's budget ran out before its tries did: the budget, and the tries it was allowed.
struct RanOut: Equatable {
  let budget: Duration
  let limit: Int
  /// How many states were visited, where every state was to be; else nil.
  var states: Int?
}

extension Run {
  /// Whether its budget has run out: it's past it, by its stopwatch, with a try in `count` run, as
  /// a pass must have checked something (decision 213).
  func outOfTime(after count: Count) -> Bool {
    Budget.spent(settings.budget, after: elapsed()) && count.tried > 0
  }

  /// Where its budget ran out, when it passed having made fewer tries than `sources` allowed with
  /// one still left: only its budget stops a run that passes short of its tries. Every value
  /// having run, with some discarded, is no budget's doing.
  func ranOut(_ count: Count, _ sources: Sources) -> RanOut? {
    guard count.tried < sources.limit, sources.more(after: count), let budget = settings.budget
    else { return nil }
    return RanOut(budget: budget, limit: sources.limit, states: sources.states?.visited)
  }

  /// `proptastic: fee() passed 40 of 100 tries before its budget of 2s ran out`: the tries
  /// `count` says passed, of those it was allowed.
  func budgetLine(_ ranOut: RanOut, _ count: Count) -> String {
    if let states = ranOut.states {
      return "proptastic: \(shown) passed in \(counted(states, "state", "states")) so far, before "
        + "its budget of \(Budget.said(ranOut.budget)) ran out"
    }
    return "proptastic: \(shown) passed \(grouped(count.tried)) of "
      + "\(counted(ranOut.limit, "try", "tries")) before its budget of "
      + "\(Budget.said(ranOut.budget)) ran out"
  }
}
