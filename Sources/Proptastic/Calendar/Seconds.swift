/// `nanos` nanoseconds as seconds: the `Double` nearest them, as dividing once rounds. So a time
/// on a grid of milliseconds is `Double(k) / 1_000`, the seconds its `k`th millisecond reads as,
/// and a later time is never fewer seconds. Adding a day's seconds to a time's would round twice,
/// and could land a `Double` off the nearest.
func seconds(nanos: Int128) -> Double {
  guard nanos != 0 else { return 0 }
  // Within a `Double` of the nearest: the nanoseconds round once as a `Double`, then the division.
  let guess = Double(nanos) / 1e9
  if past(nanos, midway: guess, guess.nextUp) { return guess.nextUp }
  if past(nanos, midway: guess.nextDown, guess) { return guess }
  return guess.nextDown
}

/// Whether `nanos` nanoseconds are more seconds than halfway from `low` to `high`, worked out in
/// whole numbers: `2 nanos > (low + high) × 10⁹`, each side in units of `2^(least - 52)`, `least`
/// the lower of their exponents.
func past(_ nanos: Int128, midway low: Double, _ high: Double) -> Bool {
  let least = min(low.exponent, high.exponent)
  let sum = scaled(low, to: least) + scaled(high, to: least)
  // 2 nanos × 2^(52 - least), against the sum × 10⁹: whichever power of two is whole moves.
  let shift = 53 - least
  return nanos << max(shift, 0) > (sum * 1_000_000_000) << max(-shift, 0)
}

/// `value`, a `Double` other than zero, as a whole number of units of `2^(least - 52)`: its
/// significand moved up by how far its exponent is above `least`, with its sign.
private func scaled(_ value: Double, to least: Double.Exponent) -> Int128 {
  let significand = Int128(value.significandBitPattern | 1 << 52) << (value.exponent - least)
  return value.sign == .minus ? -significand : significand
}
