extension Splittable {
  /// Whether the next 32 bits' sign is set, Java's `nextBoolean()`.
  mutating func nextBoolean() -> Bool {
    nextInt() < 0
  }

  /// 1 to 16, Java's `nextInt(1, 17)`: the next value's low four bits and 1, as the span is a
  /// power of two.
  mutating func oneToSixteen() -> Int64 {
    Int64(nextInt() & 15) + 1
  }
}

/// `value` changed within `0...bound`, as Java's `Mutations` changes a choice, from the same
/// stream to the same value (decision 62): one up or down, a step of up to 16 either way, doubled,
/// halved, to its bound or to 0, or, one time in 8, anywhere: a choice's bound is where a size or
/// a number is largest, often where a score is. A change that goes below 0 is 0, and one past the
/// bound is the bound. Java's choices are signed longs read as unsigned, so the arithmetic is a
/// long's, wrapping, and only the comparison with the bound is unsigned.
func changed(_ random: inout Splittable, _ value: UInt64, bound: UInt64) -> UInt64 {
  let signed = Int64(bitPattern: value)
  let moved = move(signed, &random, bound: bound)
  let elsewhere = random.below(8) == 0
  guard bound > 0 else { return 0 }
  if elsewhere { return anywhere(upTo: bound, &random) }
  // A long past the top bit is a large unsigned choice, which only its bound clamps; one that
  // wasn't, moved below 0, is 0.
  return min(signed >= 0 ? UInt64(clamping: moved) : UInt64(bitPattern: moved), bound)
}

/// `signed` moved as the next of eight ways says.
private func move(_ signed: Int64, _ random: inout Splittable, bound: UInt64) -> Int64 {
  switch random.below(8) {
  case 0: return signed &+ 1
  case 1: return signed &- 1
  case 2: return signed &+ random.oneToSixteen()
  case 3: return signed &- random.oneToSixteen()
  case 4: return signed &* 2
  case 5: return signed / 2
  case 6: return Int64(bitPattern: bound)
  default: return 0
  }
}

/// A value drawn evenly from `0...bound`, up to a long's every value: past `2^63 - 2`, a draw past
/// the bound is drawn again.
func anywhere(upTo bound: UInt64, _ random: inout Splittable) -> UInt64 {
  // `bound` is above 0, as every caller's is.
  if bound < UInt64(Int64.max) { return UInt64(random.longBelow(Int64(bound) + 1)) }
  var drawn = random.nextLong()
  while drawn > bound { drawn = random.nextLong() }
  return drawn
}
