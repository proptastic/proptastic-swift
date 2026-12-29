/// Wide indices as their 64-bit limbs, the most significant first: how `Source.wider` draws a
/// number of any width at random by the law a single choice follows (decision 87).

/// `number`'s limbs, the most significant first: one for a number that fits 64 bits, else two.
func limbs(of number: UInt128) -> [UInt64] {
  number >> 64 == 0 ? [UInt64(number)] : [UInt64(number >> 64), UInt64(truncatingIfNeeded: number)]
}

/// `number` written in `count` limbs, one or two, the most significant first.
func limbs(of number: UInt128, count: Int) -> [UInt64] {
  Array([UInt64(number >> 64), UInt64(truncatingIfNeeded: number)].suffix(count))
}

/// The number `limbs` writes, the most significant first.
func number(of limbs: [UInt64]) -> UInt128 {
  limbs.reduce(0) { number, limb in number << 64 | UInt128(limb) }
}

/// A range's near end, as limbs, and how often the random draw lands on it.
struct Near {
  let limbs: [UInt64]
  let chance: Double
}

/// How often a whole number is one of its widths at random, besides its near end (decision 149).
let widthChance = 1.0 / 16

/// A wide index at random, as many limbs as `bound`: `near` with its chance, and one of `widths`
/// one time in 16 besides; else `bound` one time in 16, or uniform up to 3, 255 or `bound`, each a
/// third of the rest, as a single choice leans. One draw decides between `near`, a width and the
/// rest, so the near end keeps its share and a range with no widths draws as it always did.
func atRandom(
  _ random: inout SplitMix64, _ bound: [UInt64], near: Near?, widths: [[UInt64]]
) -> [UInt64] {
  if near != nil || !widths.isEmpty {
    let unit = random.unit()
    if let near, unit < near.chance {
      return near.limbs
    }
    let pastNear = unit - (near?.chance ?? 0)
    if !widths.isEmpty && pastNear < widthChance {
      return widths[Int(random.upTo(UInt64(widths.count - 1)))]
    }
  }
  let bucket = random.next() % 16
  if bucket == 0 {
    return bound
  }
  let most: [UInt64] = [small(3, bound), small(255, bound), bound][Int(bucket % 3)]
  return upTo(&random, most)
}

/// `atRandom` for `whole`, whose largest index, `bound`, fits one choice: the same draws from the
/// same stream, its widths listed only when the draw lands on one, as most don't.
func oneAtRandom(_ random: inout SplitMix64, _ bound: UInt64, _ whole: Whole) -> UInt64 {
  let near = whole.nearEnd()
  guard near != nil || whole.hasWidths else { return leaning(&random, bound) }
  let unit = random.unit()
  if let near, unit < nearEndChance {
    return UInt64(near)
  }
  let pastNear = unit - (near == nil ? 0 : nearEndChance)
  if pastNear < widthChance {
    let widths = whole.widths()
    if !widths.isEmpty {
      return UInt64(widths[Int(random.upTo(UInt64(widths.count - 1)))])
    }
  }
  return leaning(&random, bound)
}

/// `number`, a small one, in as many limbs as `bound`, or `bound` where it's less.
func small(_ number: UInt64, _ bound: [UInt64]) -> [UInt64] {
  var limbs = [UInt64](repeating: 0, count: bound.count)
  limbs[limbs.count - 1] = number
  return bound.lexicographicallyPrecedes(limbs) ? bound : limbs
}

/// Uniform in `0...bound`, as many limbs as `bound`. Below the first limb that isn't 0 the rest
/// are drawn: one alone as a single choice is, several as fresh 64-bit values, the first cut to
/// its limb's width, redrawn while they're past `bound`.
func upTo(_ random: inout SplitMix64, _ bound: [UInt64]) -> [UInt64] {
  let zeros = bound.firstIndex { limb in limb != 0 } ?? bound.count - 1
  let lead = bound[..<zeros]
  let rest = Array(bound[zeros...])
  if rest.count == 1 {
    return lead + [random.upTo(rest[0])]
  }
  let mask = UInt64.max >> rest[0].leadingZeroBitCount
  var bits = drawn(&random, count: rest.count, mask: mask)
  while rest.lexicographicallyPrecedes(bits) {
    bits = drawn(&random, count: rest.count, mask: mask)
  }
  return lead + bits
}

/// `count` fresh 64-bit values, the first cut to `mask`.
private func drawn(_ random: inout SplitMix64, count: Int, mask: UInt64) -> [UInt64] {
  var bits = (0..<count).map { _ in random.next() }
  bits[0] &= mask
  return bits
}
