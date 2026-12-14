/// A choice changed, as the Java edition's `Mutations` changes one for `target`'s climb (decision
/// 62) and a search's changes (decision 69): from the same stream, to the same value. Java's
/// choices are signed longs read as unsigned, so the arithmetic is a long's, wrapping, and only
/// the comparison with the bound is unsigned.
enum Changed {
  /// `value` changed within `0...bound`: one up or down, a step of up to 16 either way, doubled,
  /// halved, to its bound or to 0, or, one time in 8, anywhere: a choice's bound is where a size
  /// or a number is largest, often where a score is. A change that goes below 0 is 0, and one past
  /// the bound is the bound.
  static func value(_ random: inout Splittable, _ value: UInt64, bound: UInt64) -> UInt64 {
    let signed = Int64(bitPattern: value)
    let moved = Self.moved(&random, signed, bound: bound)
    let anywhere = random.below(8) == 0
    if bound == 0 { return 0 }
    if anywhere { return Self.anywhere(upTo: bound, &random) }
    // Below 0 from a long that wasn't is 0: a long past the top bit is a large unsigned choice,
    // and only its bound clamps it.
    let floored = signed < 0 ? moved : max(moved, 0)
    return min(UInt64(bitPattern: floored), bound)
  }

  /// `signed` moved one of eight ways, as a long moves, wrapping.
  private static func moved(_ random: inout Splittable, _ signed: Int64, bound: UInt64) -> Int64 {
    switch random.below(8) {
    case 0: signed &+ 1
    case 1: signed &- 1
    case 2: signed &+ random.oneToSixteen()
    case 3: signed &- random.oneToSixteen()
    case 4: signed &* 2
    case 5: signed / 2
    case 6: Int64(bitPattern: bound)
    default: 0
    }
  }

  /// A value drawn evenly from `0...bound`, up to a long's every value: past `2^63 - 2`, a draw
  /// past the bound is drawn again.
  static func anywhere(upTo bound: UInt64, _ random: inout Splittable) -> UInt64 {
    if bound < UInt64(Int64.max) {
      return UInt64(random.longBelow(Int64(bound) + 1))
    }
    // A draw past the bound overflows when the values above the bound are added to it.
    let above = UInt64.max - bound
    var drawn = random.nextLong()
    while drawn.addingReportingOverflow(above).overflow { drawn = random.nextLong() }
    return drawn
  }
}

extension Splittable {
  /// Java's `nextInt(1, 17)`: 1 to 16, the next value's low four bits and 1, as the span is a
  /// power of two.
  mutating func oneToSixteen() -> Int64 {
    Int64(nextInt() & 15) + 1
  }

  /// Java's `nextInt(1, 9)`: 1 to 8, the next value's low three bits and 1, as the span is a
  /// power of two.
  mutating func oneToEight() -> Int {
    Int(nextInt() & 7) + 1
  }

  /// Java's `nextInt(count)`, `count` above 0, as a place in a collection of `count`.
  mutating func place(below count: Int) -> Int {
    Int(below(Int32(clamping: count)))
  }
}
