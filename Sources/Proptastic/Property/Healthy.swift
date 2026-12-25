/// What `draw` returns, and how long drawing it took by the drawing stopwatch.
func timed<T>(_ draw: () -> T) -> (T, Duration) {
  let elapsed = Stopwatch.drawing.start()
  let drawn = draw()
  return (drawn, elapsed())
}

extension Property {
  /// Says a health check is fine for this property, and why: `.allow("filter", "most strings aren't
  /// dates")`. The check isn't made. The checks are `filter`, more than 3 in 4 of the first random
  /// tries discarded or of the values filters drew rejected; `large`, more than 1 in 4 draws taking
  /// over 10,000 choices; and `slow`, drawing them taking over a second, which only warns. Any
  /// other name is refused.
  ///
  /// ```swift
  /// let tens = integers(Int.self).atLeast(0).atMost(99).filter { number in number % 10 == 0 }
  /// await forAll(tens).allow("filter", "one number in ten is a multiple of ten").check { ten in
  ///   #expect(ten % 10 == 0)
  /// }
  /// ```
  public func allow(_ check: String, _ reason: String) -> Self {
    var property = self
    property.refusal = refusal ?? Health.refusal(of: check)
    property.allowed[check] = reason
    return property
  }
}

extension Run {
  /// Counts `attempt`, which went as `ending`, in `health` where it was drawn at random, and
  /// judges the checks once their window is full: whether the run goes on.
  func healthy(_ health: inout Health, after attempt: Attempt, _ ending: Ending) -> Bool {
    guard attempt.source.afresh else { return true }
    health.count(attempt.source, discarded: !ending.ran, took: attempt.took)
    return !health.full || healthy(&health, after: attempt.count)
  }

  /// Judges the health checks, if they still wait to be, warning on stderr when drawing was slow:
  /// whether the run goes on, as it doesn't past a check it fails after the tries `count` says were
  /// made, which is said.
  func healthy(_ health: inout Health, after count: Count) -> Bool {
    guard health.waiting else { return true }
    let failed = health.judge()
    var facts: [Fact] = []
    if let line = rerun(from: seed) { facts.append(Fact(key: "rerun", value: line)) }
    let slowly = "proptastic: \(shown) drew slowly (seed \(seed))"
    if let slow = health.slow(slowly, facts: facts, width: width) { reporting.warn(slow) }
    guard !failed.isEmpty else { return true }
    let header = "\(shown) failed a health check (seed \(seed))"
    inconclusive(
      .healthCheck, failed.map(\.key), after: count.made,
      Health.failure(header, failed: failed, facts: facts, width: width))
    return false
  }
}
