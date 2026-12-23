/// The most runs changing two places at once takes before it gives up, and the most candidates one
/// of its moves looks at, as a long input has very many pairs.
private let mostTogether = 400

/// The longest run of choices swapped, as long as the longest a pass deletes.
private let longestSwapped = 8

/// The first simpler failure from `start`, which fails, that changing two places at once gives, or
/// `start`, within `budget` runs of `test`: what shrinking tries once bringing the draws together
/// is stuck too (decision 202).
func together(_ start: Typed, budget: Int, seeing test: ShrinkTest) async -> Shrunk {
  let shrinker = Shrinker(start, budget: min(budget, mostTogether), seeing: test)
  var progress = await shrinker.deleteAndLower()
  if !progress { progress = await shrinker.moveToNext() }
  if !progress { progress = await shrinker.swapNeighbours() }
  if !progress { await shrinker.lowerAndRaise() }
  return Shrunk(choices: shrinker.current, steps: shrinker.steps, runs: shrinker.runs)
}

/// Two places changed in one step: an element deleted and the numbers past it lowered, as an index
/// into a list is one less once an element before it goes; an amount moved from a number to the
/// next, as where only their sum matters; and two neighbouring runs of choices swapped, as a
/// tree's branches are. Changing either place alone passes, so every other pass stops short of
/// these. Last, a number lowered while a later choice, under any bound, is raised (decision 203), as
/// where a tree's key can go to its simplest only if another takes its place. Each stops at the
/// first step kept, or once the budget is spent.
extension Shrinker {
  /// The first of `candidates` that fails and is simpler: whether one was.
  private func first(of candidates: some Sequence<[Choice]>) async -> Bool {
    for candidate in candidates.prefix(mostTogether) where await attempt(candidate) {
      return true
    }
    return false
  }

  /// Each element deleted, with the numbers left lowered.
  fileprivate func deleteAndLower() async -> Bool {
    let (choices, spans) = (current.choices, current.spans)
    let elements = (0..<spans.count).lazy.filter { span in spans.label(span) == .element }
    return await first(
      of: elements.flatMap { span in
        var left = choices
        left.removeSubrange(spans.from(span)..<spans.to(span))
        return loweredByOne(left)
      })
  }

  /// An amount taken off each number and added to the next, where they're drawn under one bound, so
  /// mean alike: by twos, which keep a number's sign, then by ones.
  fileprivate func moveToNext() async -> Bool {
    let numbers = numbers(in: current.choices)
    for (first, next) in zip(numbers, numbers.dropFirst()) where bound(first) == bound(next) {
      if await move(from: first, to: next, by: 2) { return true }
      if await move(from: first, to: next, by: 1) { return true }
    }
    return false
  }

  /// As many times `step` taken off the choice at `first` and added to the one at `next` as still
  /// fails; `next` stops at its bound, which an amount past it reaches.
  private func move(from first: Int, to next: Int, by step: UInt64) async -> Bool {
    let (one, two, bound) = (value(first), value(next), bound(next))
    let most = one / step
    if most == 0 { return false }
    // `kept` of the most steps kept back: 0 moves every step, `most` none.
    let moved = { (kept: UInt64) async -> Bool in
      let by = (most - kept) * step
      let raised = two + min(by, bound - two)
      return await self.attempt(values: [(first, one - by), (next, raised)])
    }
    if await moved(0) { return true }
    return await halve(most, moved)
  }

  /// Each two neighbouring runs of choices swapped, where they start under one bound, as two draws
  /// of one kind do, and that puts the smaller first. A date's day and its zone don't mean alike.
  fileprivate func swapNeighbours() async -> Bool {
    let now = current.choices
    let alike = neighbours(now.count).lazy.filter { first, second in
      now[first.lowerBound].bound == now[second.lowerBound].bound
    }
    return await first(
      of: alike.compactMap { first, second in
        let whole = first.lowerBound..<second.upperBound
        let swapped = now[second] + now[first]
        guard swapped.lazy.map(\.value).lexicographicallyPrecedes(now[whole].lazy.map(\.value))
        else { return nil }
        return Array(now[..<whole.lowerBound] + swapped + now[whole.upperBound...])
      })
  }

  /// Each number that isn't 0 lowered, with each choice after it raised, within its bound.
  fileprivate func lowerAndRaise() async {
    let now = current.choices
    _ = await first(
      of: trades.lazy.flatMap { trade in
        numbers(in: now).lazy.flatMap { at in trade.each(now, at) }
      })
  }
}

/// How far a number is lowered, to 0 or by one, and a later choice raised, in one step.
private struct Trade {
  let toZero: Bool
  let raise: UInt64

  /// `now` with the number at `at` lowered, and one choice after it raised within its bound: none
  /// for 0, or for 1 by one, which is to 0.
  func each(_ now: [Choice], _ at: Int) -> some Sequence<[Choice]> {
    let value = now[at].value
    let changes = toZero ? value > 0 : value > 1
    let later = changes ? at + 1..<now.count : 0..<0
    return later.lazy.filter { to in now[to].bound - now[to].value >= raise }.map { to in
      var traded = now
      traded[at].value = toZero ? 0 : value - 1
      traded[to].value += raise
      return traded
    }
  }
}

private let trades = [
  Trade(toZero: true, raise: 1), Trade(toZero: false, raise: 1), Trade(toZero: false, raise: 2),
]

/// Every number in `left` lowered by one, then one of them; nothing where there's none, as a pass
/// has tried a deletion alone.
private func loweredByOne(_ left: [Choice]) -> [[Choice]] {
  let numbers = numbers(in: left).filter { at in left[at].value > 0 }
  if numbers.isEmpty { return [] }
  return ([numbers] + numbers.map { at in [at] }).map { places in
    var lowered = left
    for at in places {
      lowered[at] = Choice(value: left[at].value - 1, bound: left[at].bound)
    }
    return lowered
  }
}

/// Where `choices` has a number, a choice with more than two values, not a flag.
private func numbers(in choices: [Choice]) -> [Int] {
  choices.indices.filter { at in choices[at].bound > 1 }
}

/// Where each two neighbouring runs of up to `longestSwapped` of `count` choices are.
private func neighbours(_ count: Int) -> some Sequence<(Range<Int>, Range<Int>)> {
  let ends = { (from: Int) in (from..<min(count, from + longestSwapped)).lazy.map { end in end + 1 }
  }
  return (0..<count).lazy.flatMap { from in
    ends(from).lazy.flatMap { middle in
      ends(middle).lazy.map { to in (from..<middle, middle..<to) }
    }
  }
}
