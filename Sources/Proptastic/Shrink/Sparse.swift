/// The most `divideEach` divides a choice by.
let mostDividedBy: UInt64 = 8

/// The least `divideEach` divides a choice by: halving is `lowerEach`'s.
let leastDividedBy: UInt64 = 3

/// How many of the lowest values `scanEachUp` tries for a choice: 1 up to 63.
let lowestScanned: UInt64 = 64

/// Probes for a failure only a few values cause. A binary search finds a choice's least failing
/// value only where every value above it fails too; where only a few fail, a date failing on the
/// month ends `plusMonths` clamps or a year failing every 400th, it stops at a failing value whose
/// neighbour below passes, and halving or stepping down can't cross the gap (decision 182).
extension Shrinker {
  /// Tries each choice divided by 8 down to 3, the smallest result first, keeping the first that
  /// fails: a failure every 400th value goes from 2800 to 400, which halving can't reach from an
  /// odd multiple.
  func divideEach() async -> Bool {
    var progress = false
    var at = 0
    while at < count {
      progress = await dividedDown(at, value(at)) || progress
      at += 1
    }
    return progress
  }

  /// Whether the choice at `at`, `value`, still fails divided by one of 8 down to 3.
  private func dividedDown(_ at: Int, _ value: UInt64) async -> Bool {
    var divisor = mostDividedBy
    while divisor >= leastDividedBy {
      let lower = value / divisor
      if lower > 0, await attempt(at: at, lower) { return true }
      divisor -= 1
    }
    return false
  }

  /// Tries each choice at 1, 2, and up to 63, below it, keeping the first that fails: the least
  /// failing value there, however few between it and the choice fail.
  func scanEachUp() async -> Bool {
    var progress = false
    var at = 0
    while at < count {
      progress = await scannedUp(at, value(at)) || progress
      at += 1
    }
    return progress
  }

  /// Whether the choice at `at`, `value`, fails at one of its lowest values below it.
  private func scannedUp(_ at: Int, _ value: UInt64) async -> Bool {
    var lower: UInt64 = 1
    while lower < min(value, lowestScanned) {
      if await attempt(at: at, lower) { return true }
      lower += 1
    }
    return false
  }
}
