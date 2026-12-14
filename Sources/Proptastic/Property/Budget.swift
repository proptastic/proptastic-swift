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
}

extension Run {
  /// Whether its budget has run out: it's past it, by its stopwatch.
  var outOfTime: Bool { Budget.spent(settings.budget, after: elapsed()) }

  /// The budget it ran out of, when it made fewer tries than the `limit` it was allowed and
  /// passed: only its budget stops a run short of its tries and passes it.
  func ranOut(_ count: Count, of limit: Int) -> Duration? {
    count.tried < limit ? settings.budget : nil
  }

  /// Says, on standard error, that it passed `count`'s tries of the `limit` it was allowed before
  /// `budget` ran out: `proptastic: fee() passed 40 of 100 tries before its budget of 2s ran out`.
  func noteRanOut(_ budget: Duration, _ count: Count, of limit: Int) {
    reporting.note(
      "proptastic: \(name) passed \(grouped(count.tried)) of \(counted(limit, "try", "tries")) "
        + "before its budget of \(Budget.said(budget)) ran out")
  }
}
