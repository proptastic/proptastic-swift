/// How far above the lower of two draws the higher is set, after equal to it: a number one more
/// is a choice or two above, as a number's choices step between its signs.
let raisings: [UInt64] = [1, 2]

/// How many runs go by between rounds of passes before the property's draws are brought together,
/// and an amount moved from a number to the next, though the passes aren't stuck: two draws that
/// must stay one apart, or whose sum must stay above some limit, go down a little each round, and
/// spent the whole budget on the way, where these take some 20 runs, or 100.
let relatedEvery = 500

/// The smallest failing choices from `start` within `budget` runs: shrunk, then, while bringing
/// the property's draws together (decision 193), changing two places at once (decision 202), or
/// changing a recursive value's shape (decision 207) makes them smaller still, shrunk again from
/// there. A recursive value takes up to twice the budget, as its shape has many changes to try.
func shrunkRelated(
  _ start: Typed, budget most: Int = shrinkBudget, seeing test: ShrinkTest
) async -> Shrunk {
  let budget = Branches(start) == nil ? most : most * 2
  var shrunk = Shrunk(choices: start, steps: 0, runs: 0)
  var steps: Int
  repeat {
    let left = { budget - shrunk.runs }
    shrunk = shrunk.then(await shrinkRelating(shrunk.choices, budget: left(), seeing: test))
    steps = shrunk.steps
    shrunk = shrunk.then(await related(shrunk.choices, budget: left(), seeing: test))
    if shrunk.steps == steps {
      shrunk = shrunk.then(await together(shrunk.choices, budget: left(), seeing: test))
    }
    if shrunk.steps == steps {
      shrunk = shrunk.then(await reshaped(shrunk.choices, budget: left(), seeing: test))
    }
    // Once the budget is spent, none tries anything, so none takes a step.
  } while shrunk.steps != steps
  return shrunk
}

/// `shrink`, the property's draws brought together along the way too.
private func shrinkRelating(_ start: Typed, budget: Int, seeing test: ShrinkTest) async -> Shrunk {
  let shrinker = Shrinker(start, budget: budget, seeing: test)
  await shrinker.runRelating()
  return Shrunk(choices: shrinker.current, steps: shrinker.steps, runs: shrinker.runs)
}

/// The best from `start`, which fails, with the property's draws brought together, within
/// `budget` runs of `test`: what shrinking runs once the shared passes are stuck.
func related(_ start: Typed, budget: Int, seeing test: ShrinkTest) async -> Shrunk {
  let shrinker = Shrinker(start, budget: budget, seeing: test, nested: true)
  while await shrinker.relateDraws() {}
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
  /// Brings each two of the property's draws together, as `related` says: whether any step was
  /// kept. Once the budget is spent, no candidate runs, so none is.
  func relateDraws() async -> Bool {
    let before = steps
    let count = draws().count
    for later in 1..<max(count, 1) {
      for earlier in 0..<later { await relate(earlier, later) }
    }
    return steps > before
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
  private func relate(_ earlier: Int, _ later: Int) async {
    let draws = draws()
    let (one, two) = (draws[earlier], draws[later])
    let (first, second) = (segment(one), segment(two))
    guard first != second, first.map(\.bound) == second.map(\.bound) else { return }
    let (low, high) = shortlex(first, second) == .before ? (one, two) : (two, one)
    // Where the two differ last, so `xs = [0], ys = [1]` relate by the element, not the flag that
    // ends the list: a number's one choice, where it's the only one.
    let at = differing(first, second)
    for raise in [0] + raisings {
      guard let raised = raised(segment(low), by: raise, at: at),
        shortlex(raised, segment(high)) == .before
      else { continue }
      if await attempt(replacing: [(high, raised)]) { return }
    }
    if await lowerBoth(one.lowerBound + at, two.lowerBound + at) { return }
    await zeroedAndRaised(low, high, at: at)
  }

  /// The lower of two draws at `low`, its choices all 0, else only the one at `at`, where the two
  /// differed, as a list all 0 is empty; and the higher at `high` equal to it, then one or two
  /// choices above it there: where lowering both together can't reach the least pair, as a
  /// number's choices step between its signs, `a = 1, b = 2` to `a = 0, b = 1`.
  private func zeroedAndRaised(_ low: Range<Int>, _ high: Range<Int>, at: Int) async {
    let lower = segment(low)
    let simplest = lower.map { choice in Choice(value: 0, bound: choice.bound) }
    var there = lower
    there[at] = simplest[at]
    for zeroed in [simplest, there] {
      for raise in [0] + raisings {
        guard let raised = raised(zeroed, by: raise, at: at) else { continue }
        if await attempt(replacing: [(low, zeroed), (high, raised)]) { return }
      }
    }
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
    let before = steps
    let (one, two) = (value(first), value(second))
    for step: UInt64 in [2, 1] {
      let most = min(one, two) / step
      guard most > 0 else { continue }
      // `kept` of the most steps kept back: 0 lowers both by every step, `most` by none.
      let lowered = { (kept: UInt64) in
        let by = (most - kept) * step
        return await self.attempt(values: [(first, one - by), (second, two - by)])
      }
      if await lowered(0) { break }
      if await halve(most, lowered) { break }
    }
    return steps > before
  }
}

/// `low` with its choice at `at`, its last if nil, `raise` higher, if that's within its bound.
func raised(_ low: [Choice], by raise: UInt64, at: Int? = nil) -> [Choice]? {
  guard let at = at ?? (low.isEmpty ? nil : low.count - 1), low.indices.contains(at) else {
    return nil
  }
  let choice = low[at]
  let raised = choice.value.addingReportingOverflow(raise)
  guard !raised.overflow, raised.partialValue <= choice.bound else { return nil }
  var result = low
  result[at] = Choice(value: raised.partialValue, bound: choice.bound)
  return result
}

/// The last place two draws of as many choices differ, or the last place when they're equal
/// (decision 193): where a draw of several choices is raised and lowered. `relate` asks only of
/// draws drawn alike, so the two are always as long.
func differing(_ first: [Choice], _ second: [Choice]) -> Int {
  first.indices.last { first[$0] != second[$0] } ?? max(first.count - 1, 0)
}
