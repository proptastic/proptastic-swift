/// Unicode scalars as ranges of code points, in order, none overlapping or touching and none
/// holding a surrogate: the characters one part of a pattern can draw.
struct ScalarSet: Equatable, Sendable {
  /// The last code point, U+10FFFF.
  static let last: UInt32 = 0x10_FFFF

  /// Its code points.
  let ranges: [ClosedRange<UInt32>]

  /// The code points of `ranges`, in any order, overlapping or not, less the surrogates, which no
  /// `Unicode.Scalar` is.
  init(_ ranges: [ClosedRange<UInt32>]) {
    self.ranges = merged(ranges.flatMap(withoutSurrogates))
  }

  /// Every scalar `holds` says is in it, each asked in turn.
  static func of(where holds: (Unicode.Scalar) -> Bool) -> ScalarSet {
    let held = (0...last).compactMap { point in Unicode.Scalar(point) }.filter(holds)
    return ScalarSet(held.map { scalar in scalar.value...scalar.value })
  }

  /// The scalars in either.
  func union(_ other: ScalarSet) -> ScalarSet {
    ScalarSet(ranges + other.ranges)
  }

  /// Every scalar it doesn't hold.
  var inverted: ScalarSet {
    var gaps: [ClosedRange<UInt32>] = []
    var next: UInt32 = 0
    for range in ranges {
      if range.lowerBound > next {
        gaps.append(next...(range.lowerBound - 1))
      }
      next = range.upperBound + 1
    }
    if next <= Self.last {
      gaps.append(next...Self.last)
    }
    return ScalarSet(gaps)
  }

  /// Whether it holds the code point `point`.
  func holds(_ point: UInt32) -> Bool {
    ranges.contains { range in range.contains(point) }
  }

  /// How many scalars it holds.
  var size: UInt64 {
    ranges.reduce(0) { total, range in total + UInt64(range.count) }
  }

  /// The scalar whose code point is `point`, which isn't a surrogate.
  static func scalar(_ point: UInt32) -> Unicode.Scalar {
    StringOrder.scalar(at: StringOrder.place(ofPoint: point))
  }
}

/// The parts of `range` either side of the surrogates.
private func withoutSurrogates(_ range: ClosedRange<UInt32>) -> [ClosedRange<UInt32>] {
  let first = StringOrder.surrogate
  let last = first + StringOrder.surrogates - 1
  let parts = [
    (range.lowerBound, min(range.upperBound, first - 1)),
    (max(range.lowerBound, last + 1), range.upperBound),
  ]
  return parts.filter { part in part.0 <= part.1 }.map { part in part.0...part.1 }
}

/// `ranges` in order, those that overlap or touch made one.
private func merged(_ ranges: [ClosedRange<UInt32>]) -> [ClosedRange<UInt32>] {
  // Each range as one number, its lower bound above its upper, so they sort by lower bound
  // without a comparison of their own.
  let keys = ranges.map { range in UInt64(range.lowerBound) << 32 | UInt64(range.upperBound) }
  var merged: [ClosedRange<UInt32>] = []
  for key in keys.sorted() {
    let range = UInt32(key >> 32)...UInt32(truncatingIfNeeded: key)
    if let open = merged.last, range.lowerBound <= open.upperBound + 1 {
      merged[merged.count - 1] = open.lowerBound...max(open.upperBound, range.upperBound)
    } else {
      merged.append(range)
    }
  }
  return merged
}
