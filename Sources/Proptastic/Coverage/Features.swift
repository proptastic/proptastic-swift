/// What a search has reached (decisions 66 and 69): for each counter, which of eight buckets its
/// count has fallen in, 1, 2, 3, 4 to 7, 8 to 15, 16 to 31, 32 to 127 and 128 or more. A counter
/// at a bucket is a feature, and an input that reaches one no input before it did is worth keeping.
///
/// The instrumented code counts with a plain add, so a count wraps at 256 where decision 66's
/// saturates at 255: an edge taken 256 times reads as never taken, and one taken 300 times is in
/// the bucket of 44.
struct Features: Sendable {
  /// For each counter reached, a bit for each bucket its count has been in.
  private var seen: [Int: UInt8] = [:]
  /// How many features, a counter at a bucket, have been reached.
  private(set) var count = 0

  /// How many counters, the edges, have been reached.
  var edges: Int { seen.count }

  /// The bucket a count falls in: nil for 0, 0 for one, up to 7 for 128 or more.
  static func bucket(_ count: UInt8) -> Int? {
    switch count {
    case 0: nil
    case 1...3: Int(count) - 1
    case 4...31: Int.bitWidth - Int(count).leadingZeroBitCount
    case 32...127: 6
    default: 7
    }
  }

  /// Adds what `counts`, the counts after one input, reached: how many features it was the first
  /// to reach.
  mutating func add(_ counts: [UInt8]) -> Int {
    var added = 0
    for (index, count) in counts.enumerated() {
      guard let bucket = Self.bucket(count) else { continue }
      let before = seen[index, default: 0]
      let bit: UInt8 = 1 << bucket
      guard before & bit == 0 else { continue }
      seen[index] = before | bit
      added += 1
    }
    count += added
    return added
  }
}
