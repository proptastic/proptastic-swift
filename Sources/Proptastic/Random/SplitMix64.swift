/// SplitMix64: each value the next of a 64-bit counter's walk, its bits spread by `mixed`. What a
/// try's random choices come from, as in proptastic-rs.
struct SplitMix64 {
  private var state: UInt64

  /// The walk from `seed`: the same seed walks the same way.
  init(seed: UInt64) {
    state = seed
  }

  /// The next 64 random bits.
  mutating func next() -> UInt64 {
    state &+= Splittable.gamma
    return mixed(state)
  }

  /// Uniform in `0...bound`, without the bias a remainder would give the small values: Lemire's
  /// method, the high half of a 128-bit product, redrawn in the sliver that would make some values
  /// one more likely than the rest.
  mutating func upTo(_ bound: UInt64) -> UInt64 {
    guard bound < .max else { return next() }
    let span = bound + 1
    let floor = (0 &- span) % span
    var product = next().multipliedFullWidth(by: span)
    while product.low < floor {
      product = next().multipliedFullWidth(by: span)
    }
    return product.high
  }

  /// A number from 0 up to 1, not including it: the top 53 bits of the next value.
  mutating func unit() -> Double {
    Double(next() >> 11) * (1.0 / Double(UInt64(1) << 53))
  }
}
