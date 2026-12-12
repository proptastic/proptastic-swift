/// Java's `SplittableRandom`, draw for draw: what the coverage-guided search draws its changes
/// to choices from (decision 69), as proptastic-rs's search does. A try's own choices come from
/// `SplitMix64` instead. Each edition turns a seed into choices with a generator of its own, and
/// the same choices draw the same values in every edition (the contract's `counterexamples`);
/// this one is Java's, as Rust's is, so its draws can be checked against Java's own.
struct Splittable {
  /// The step each draw adds to the state: the golden ratio's 64 bits.
  static let gamma: UInt64 = 0x9E37_79B9_7F4A_7C15

  private var state: UInt64

  /// The generator Java's `new SplittableRandom(seed)` is.
  init(seed: UInt64) {
    state = seed
  }

  private mutating func nextSeed() -> UInt64 {
    state &+= Self.gamma
    return state
  }

  /// 64 random bits, Java's `nextLong()`.
  mutating func nextLong() -> UInt64 {
    mixed(nextSeed())
  }

  /// 32 random bits, Java's `nextInt()`: a mix of its own, not the top of `nextLong()`.
  mutating func nextInt() -> Int32 {
    var bits = nextSeed()
    bits = (bits ^ (bits >> 33)) &* 0x62A9_D9ED_7997_05F5
    return Int32(truncatingIfNeeded: ((bits ^ (bits >> 28)) &* 0xCB24_D0A5_C88C_35B3) >> 32)
  }

  /// A whole number from 0 up to `bound`, not including it, Java's `nextInt(bound)`: a power of
  /// two takes the low bits, anything else redraws past the last whole multiple. `bound` is
  /// positive, as every caller's is.
  mutating func below(_ bound: Int32) -> Int32 {
    let most = bound &- 1
    let bits = nextInt()
    if bound & most == 0 { return bits & most }
    var unsigned = Int32(bitPattern: UInt32(bitPattern: bits) >> 1)
    var remainder = unsigned % bound
    // Past the last whole multiple of the bound, the sum wraps below zero: draw again.
    while unsigned &+ most &- remainder < 0 {
      unsigned = Int32(bitPattern: UInt32(bitPattern: nextInt()) >> 1)
      remainder = unsigned % bound
    }
    return remainder
  }

  /// A whole number from 0 up to `bound`, not including it, Java's `nextLong(bound)`. `bound` is
  /// positive, as every caller's is.
  mutating func longBelow(_ bound: Int64) -> Int64 {
    let most = bound &- 1
    let bits = Int64(bitPattern: nextLong())
    if bound & most == 0 { return bits & most }
    var unsigned = Int64(bitPattern: UInt64(bitPattern: bits) >> 1)
    var remainder = unsigned % bound
    // Past the last whole multiple of the bound, the sum wraps below zero: draw again.
    while unsigned &+ most &- remainder < 0 {
      unsigned = Int64(bitPattern: nextLong() >> 1)
      remainder = unsigned % bound
    }
    return remainder
  }

  /// A number from 0 up to 1, not including it, Java's `nextDouble()`: the top 53 bits of the
  /// next long.
  mutating func nextDouble() -> Double {
    Double(nextLong() >> 11) * (1.0 / Double(UInt64(1) << 53))
  }
}

/// `value`'s bits spread over all 64, so inputs a few apart give outputs nothing alike: Stafford's
/// mix 13, the finaliser `SplittableRandom` draws each value through.
func mixed(_ value: UInt64) -> UInt64 {
  var bits = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
  bits = (bits ^ (bits >> 27)) &* 0x94D0_49BB_1331_11EB
  return bits ^ (bits >> 31)
}
