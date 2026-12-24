/// Lowering a wide value as one number: a run of full 64-bit choices, the most significant first,
/// where lowering one choice alone can't borrow from the one before, so `[1, 0]` reaches `[0, 2]`.
extension Shrinker {
  /// Each run of two or more full 64-bit choices lowered as one number: by halving, then among the
  /// numbers of its parity, then by stepping down a few (decision 215).
  func lowerWideEach() async -> Bool {
    var progress = false
    var at = 0
    while at < count {
      if let length = fullRun(at) {
        progress = await lowerWide(at, length) || progress
      }
      at += 1
    }
    return progress
  }

  /// How many full 64-bit choices there are in a row from `at`, where there are two or more.
  private func fullRun(_ at: Int) -> Int? {
    guard bound(at) == .max, at + 1 < count, bound(at + 1) == .max else { return nil }
    return 2 + (at + 2..<count).prefix { place in bound(place) == .max }.count
  }

  /// The `length` choices from `at` lowered as one number: to 0, else by halving, then among the
  /// numbers of its parity, then by stepping down a few, each step halved again.
  private func lowerWide(_ at: Int, _ length: Int) async -> Bool {
    let value = current.choices[at..<at + length].map(\.value)
    let zero = [UInt64](repeating: 0, count: length)
    if value == zero { return false }
    if await attemptWide(at, zero) { return true }
    var least = value
    var lower: [UInt64]? = value
    while let from = lower {
      least = await halvedAlike(at, halved(at, from) { number in number })
      lower = await steppedDown(at, least)
    }
    return least.lexicographicallyPrecedes(value)
  }

  /// The least number a binary search between 0 and `value` finds that fails, each tried as what
  /// `written` makes of it.
  private func halved(
    _ at: Int, _ value: [UInt64], as written: ([UInt64]) -> [UInt64]
  ) async -> [UInt64] {
    var (low, high) = ([UInt64](repeating: 0, count: value.count), value)
    while moreThanOneApart(low, high) {
      let mid = midpoint(low, high)
      if await attemptWide(at, written(mid)) {
        high = mid
      } else {
        low = mid
      }
    }
    return high
  }

  /// `halved` among the odd numbers alone where `value` is odd, the even where it's even: a whole
  /// number's choices step between the signs, so half of a positive number's midpoints are negative
  /// ones, which pass, and the search goes up where it should go down.
  private func halvedAlike(_ at: Int, _ value: [UInt64]) async -> [UInt64] {
    let zero = [UInt64](repeating: 0, count: value.count)
    let odd = value[value.count - 1] & 1
    let one = twice(zero, 1)
    var half = midpoint(zero, value)
    // Nothing odd is below 1, so there's nothing left to halve.
    if odd == 1, value != one, await attemptWide(at, one) { half = zero }
    return twice(await halved(at, half) { number in twice(number, odd) }, odd)
  }

  /// The first number a step or a few below `value` that still fails, if one does.
  private func steppedDown(_ at: Int, _ value: [UInt64]) async -> [UInt64]? {
    for step in 1...stepsDown {
      if let lower = less(value, step), await attemptWide(at, lower) { return lower }
    }
    return nil
  }

  /// The best with the choices from `at` written as `limbs`, if they're all still in it.
  private func attemptWide(_ at: Int, _ limbs: [UInt64]) async -> Bool {
    await attempt(values: limbs.enumerated().map { place, limb in (at + place, limb) })
  }
}

/// Whether `high` is more than one above `low`, each as 64-bit limbs, the most significant first.
func moreThanOneApart(_ low: [UInt64], _ high: [UInt64]) -> Bool {
  guard let below = less(high, 1) else { return false }
  return low.lexicographicallyPrecedes(below)
}

/// Halfway from `low` to `high`, rounded down.
func midpoint(_ low: [UInt64], _ high: [UInt64]) -> [UInt64] {
  var sum = [UInt64](repeating: 0, count: low.count)
  var carry: UInt64 = 0
  for place in low.indices.reversed() {
    let (partial, first) = low[place].addingReportingOverflow(high[place])
    let (total, second) = partial.addingReportingOverflow(carry)
    sum[place] = total
    carry = first || second ? 1 : 0
  }
  var above = carry
  return sum.map { limb in
    defer { above = limb & 1 }
    return (above << 63) | (limb >> 1)
  }
}

/// Twice `number`, and `odd`, 0 or 1, more; `number` is below half of what its limbs hold.
func twice(_ number: [UInt64], _ odd: UInt64) -> [UInt64] {
  var out = number
  var carry = odd
  for place in out.indices.reversed() {
    let over = out[place] >> 63
    out[place] = (out[place] << 1) | carry
    carry = over
  }
  return out
}

/// `number` less `small`, if that isn't below 0.
func less(_ number: [UInt64], _ small: UInt64) -> [UInt64]? {
  var out = number
  var borrow = small
  for place in out.indices.reversed() {
    let (difference, under) = out[place].subtractingReportingOverflow(borrow)
    out[place] = difference
    borrow = under ? 1 : 0
  }
  return borrow == 0 ? out : nil
}
