/// How far apart two choices may be for `swapCloser` to swap them.
let nearby = 8

/// Lowering choices: each alone, two equal ones together, and two nearby ones swapped. A pass
/// needs no check of the budget of its own: once it's spent, `attempt` runs nothing.
extension Shrinker {
  /// Lowers each choice: to 0, else to the least failing value a binary search finds, then by
  /// halving it again while that still fails.
  func lowerEach() async -> Bool {
    var progress = false
    var at = 0
    while at < count {
      let value = value(at)
      if value > 0 {
        progress = await lower(at, from: value) || progress
      }
      at += 1
    }
    return progress
  }

  /// The choice at `at`, `start`, lowered: to 0, else by binary search, then halved again and
  /// again while each half still fails, as a failure that comes and goes between 0 and the choice
  /// stops a binary search at the first pass in its path.
  private func lower(_ at: Int, from start: UInt64) async -> Bool {
    if await attempt(at: at, 0) { return true }
    // 0 passes and the value fails: the least failing value is between them.
    var progress = await halve(start) { mid in await self.attempt(at: at, mid) }
    while at < count, await loweredByHalves(at, value(at)) {
      progress = true
      await halveAt(at)
    }
    return progress
  }

  /// Between 0, which passes, and `value`, which fails: halves the gap until it finds the least
  /// value `fails` says still fails, each one it tries counted as a run.
  @discardableResult
  func halve(_ value: UInt64, _ fails: (UInt64) async -> Bool) async -> Bool {
    var progress = false
    var (low, high): (UInt64, UInt64) = (0, value)
    while high - low > 1 {
      let mid = low + (high - low) / 2
      if await fails(mid) {
        high = mid
        progress = true
      } else {
        low = mid
      }
    }
    return progress
  }

  /// Whether the choice at `at`, `value`, still fails halved, or halved again, before it's 0.
  private func loweredByHalves(_ at: Int, _ value: UInt64) async -> Bool {
    var lower = value >> 1
    while lower > 0 {
      if await attempt(at: at, lower) { return true }
      lower >>= 1
    }
    return false
  }

  /// Halves the choice at `at` toward 0, if it's still there.
  private func halveAt(_ at: Int) async {
    if at < count {
      await halve(value(at)) { mid in await self.attempt(at: at, mid) }
    }
  }

  /// Steps each choice down a few at a time, then halves again from one that fails, and tries
  /// again from there. A binary search reads a value its draw rejected, a filter's or an
  /// assumption's, as a pass, so under `filter { $0 % 2 == 0 }` it stops at 150 when 102 fails
  /// too: the rejected neighbours hide the failing ones from it.
  func stepEachDown() async -> Bool {
    var progress = false
    var at = 0
    while at < count {
      if await loweredBySteps(at, value(at)) {
        progress = true
        await halveAt(at)
      } else {
        at += 1
      }
    }
    return progress
  }

  /// Whether the choice at `at`, `value`, still fails a step or a few below.
  private func loweredBySteps(_ at: Int, _ value: UInt64) async -> Bool {
    var step: UInt64 = 1
    while step <= min(stepsDown, value) {
      if await attempt(at: at, value - step) { return true }
      step += 1
    }
    return false
  }

  /// Lowers two equal choices of one bound at once: alone, either change can make `[x, x]` pass.
  /// Each pair in turn, the first's every later choice before the next first.
  func lowerTogether() async -> Bool {
    var progress = false
    var (first, second) = (0, 1)
    while second < count {
      progress = await lowerPair(first, second) || progress
      (first, second) = second + 1 < count ? (first, second + 1) : (first + 1, first + 2)
    }
    return progress
  }

  /// The choices at `first` and `second`, if they're equal, above 0 and of one bound, lowered
  /// together: to 0, else by binary search.
  private func lowerPair(_ first: Int, _ second: Int) async -> Bool {
    let value = value(first)
    guard value > 0, self.value(second) == value, bound(second) == bound(first) else {
      return false
    }
    let pair = { (lowered: UInt64) in
      await self.attempt(values: [(first, lowered), (second, lowered)])
    }
    if await pair(0) { return true }
    return await halve(value, pair)
  }

  /// Swaps each two choices of one bound up to 8 apart when the later is lower: no lowering of one
  /// choice takes `[1, 0]` to `[0, 1]`. Each pair in turn, as `lowerTogether` takes them.
  func swapCloser() async -> Bool {
    var progress = false
    var (first, second) = (0, 1)
    while second < count {
      progress = await swap(first, second) || progress
      let next = second + 1
      let near = next < count && next - first <= nearby
      (first, second) = near ? (first, next) : (first + 1, first + 2)
    }
    return progress
  }

  /// The choices at `first` and `second` swapped, if they're of one bound and the later is lower.
  private func swap(_ first: Int, _ second: Int) async -> Bool {
    let (low, high) = (value(second), value(first))
    guard bound(first) == bound(second), high > low else { return false }
    return await attempt(values: [(first, low), (second, high)])
  }
}
