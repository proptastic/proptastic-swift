/// How far above the lower of two draws the higher is set, after equal to it: a number one more
/// is a choice or two above, as a number's choices step between its signs.
let raisings: [UInt64] = [1, 2]

/// The smallest failing choices from `start` within the budget: shrunk, then, while bringing the
/// property's draws together makes them smaller still (decision 193), shrunk again from there.
func shrunkRelated(_ start: Typed, seeing test: ShrinkTest) async -> Shrunk {
  var shrunk = await shrink(start, seeing: test)
  // Once the budget is spent, `related` tries nothing, so takes no steps, and this ends.
  var together = await related(shrunk.choices, budget: shrinkBudget - shrunk.runs, seeing: test)
  while together.steps > 0, shrunk.runs + together.runs < shrinkBudget {
    let runs = shrunk.runs + together.runs
    let steps = shrunk.steps + together.steps
    let again = await shrink(together.choices, budget: shrinkBudget - runs, seeing: test)
    shrunk = Shrunk(choices: again.choices, steps: steps + again.steps, runs: runs + again.runs)
    together = await related(shrunk.choices, budget: shrinkBudget - shrunk.runs, seeing: test)
  }
  let steps = shrunk.steps + together.steps
  return Shrunk(choices: together.choices, steps: steps, runs: shrunk.runs + together.runs)
}

/// The best from `start`, which fails, with the property's draws brought together, within
/// `budget` runs of `test`: what shrinking runs once the shared passes are stuck.
func related(_ start: Typed, budget: Int, seeing test: ShrinkTest) async -> Shrunk {
  let shrinker = Shrinker(start, budget: budget, seeing: test, nested: true)
  while !shrinker.spent, await shrinker.relateDraws() {}
  return Shrunk(choices: shrinker.current, steps: shrinker.steps, runs: shrinker.runs)
}

/// The property's draws brought together once shrinking is stuck (decision 193): where two of its
/// draws are drawn alike, the same choices under the same bounds, the higher of the two made equal
/// to the lower, or one or two choices above it, and both lowered together, the same amount off
/// each, where that still fails. A failure that needs `b = a + 1` stops, lowering one at a time,
/// wherever the search found it, `a = 37, b = 38`; lowered together it goes on to `a = 0, b = 1`.
/// Each candidate is kept only if it's simpler than the best so far, as every candidate kept is,
/// so a relation is preferred only among inputs no larger than the one shrinking found. It runs
/// outside the shared passes, so the contract's shrink traces (decision 176) are unchanged.
extension Shrinker {
  /// Brings each two of the property's draws together, as `related` says.
  func relateDraws() async -> Bool {
    var progress = false
    let count = draws().count
    for later in 1..<max(count, 1) {
      for earlier in 0..<later {
        if spent { return progress }
        progress = await relate(earlier, later) || progress
      }
    }
    return progress
  }

  /// Where each of the property's draws is in the best so far, from its first choice to the
  /// place past its last: its draws where it has several, else the fields of the record its one
  /// draw is.
  func draws() -> [Range<Int>] {
    let spans = current.spans
    var draws = spans.inside(nil, [.draw])
    if draws.count == 1, let record = spans.inside(draws[0], [.record]).first {
      draws = spans.inside(record, [.field])
    }
    return draws.map { span in spans.from(span)..<spans.to(span) }
  }

  /// The draws at `earlier` and `later`, if they're drawn alike but not the same: the higher made
  /// equal to the lower, then one or two above it, else both lowered together, else the lower
  /// made its simplest and the higher equal to it or a little above.
  private func relate(_ earlier: Int, _ later: Int) async -> Bool {
    let draws = draws()
    guard later < draws.count else { return false }
    let (one, two) = (draws[earlier], draws[later])
    let (first, second) = (segment(one), segment(two))
    guard first != second, !first.isEmpty, first.map(\.bound) == second.map(\.bound) else {
      return false
    }
    let (low, high) = shortlex(first, second) == .before ? (one, two) : (two, one)
    for raise in [0] + raisings {
      guard let raised = raised(segment(low), by: raise),
        shortlex(raised, segment(high)) == .before
      else { continue }
      if await attempt(replacing: [(high, raised)]) { return true }
    }
    if await lowerBoth(one.upperBound - 1, two.upperBound - 1) { return true }
    return await zeroedAndRaised(low, high)
  }

  /// The lower of two draws at `low`, its choices all 0, and the higher at `high` equal to it,
  /// then one or two choices above it: where lowering both together can't reach the least pair,
  /// as a number's choices step between its signs, `a = 1, b = 2` to `a = 0, b = 1`.
  private func zeroedAndRaised(_ low: Range<Int>, _ high: Range<Int>) async -> Bool {
    let zeroed = segment(low).map { choice in Choice(value: 0, bound: choice.bound) }
    for raise in [0] + raisings {
      guard let raised = raised(zeroed, by: raise) else { continue }
      if await attempt(replacing: [(low, zeroed), (high, raised)]) { return true }
    }
    return false
  }

  /// The best's choices in `range`.
  private func segment(_ range: Range<Int>) -> [Choice] {
    Array(current.choices[range])
  }

  /// The best with each range's choices replaced by its segment, as long.
  private func attempt(replacing segments: [(Range<Int>, [Choice])]) async -> Bool {
    var candidate = current.choices
    for (range, segment) in segments { candidate.replaceSubrange(range, with: segment) }
    return await attempt(candidate)
  }

  /// The choices at `first` and `second` lowered by the same amount, as far as still fails: by
  /// twos first, which keep a number's sign where its choices step between signs, then by ones.
  private func lowerBoth(_ first: Int, _ second: Int) async -> Bool {
    let (one, two) = (value(first), value(second))
    for step: UInt64 in [2, 1] {
      let most = min(one, two) / step
      guard most > 0 else { continue }
      // `kept` of the most steps kept back: 0 lowers both by every step, `most` by none.
      let lowered = { (kept: UInt64) in
        let by = (most - kept) * step
        return await self.attempt(values: [(first, one - by), (second, two - by)])
      }
      if await lowered(0) { return true }
      if await halve(most, lowered) { return true }
    }
    return false
  }
}

/// `low` with its last choice `raise` higher, if that's within its bound.
func raised(_ low: [Choice], by raise: UInt64) -> [Choice]? {
  guard let last = low.last else { return nil }
  let raised = last.value.addingReportingOverflow(raise)
  guard !raised.overflow, raised.partialValue <= last.bound else { return nil }
  return low.dropLast() + [Choice(value: raised.partialValue, bound: last.bound)]
}
