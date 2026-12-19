/// The longest a collection is unless sized.
let maxSize = 100

/// A collection's chance of one more element past its least, at random: about 7 more on average.
let moreChance = 0.875

/// How a domain's sizes are named where it refuses one: a collection's `ofSize` and `size`, or a
/// string's `ofLength` and `length`.
struct SizeWords: Equatable, Sendable {
  /// The word that sizes it: `ofSize`.
  let word: String
  /// One of its sizes: `size`.
  let noun: String
  /// The word that sets its average: `averageSize`.
  let average: String

  /// A collection's.
  static let sizes = SizeWords(word: "ofSize", noun: "size", average: "averageSize")
  /// A string's, in characters.
  static let lengths = SizeWords(word: "ofLength", noun: "length", average: "averageLength")
}

/// A collection's least and most elements, the average size asked for, if any, and why it has no
/// sizes, if it has none: `ofSize(atLeast: 9, atMost: 3)`.
public struct Sizing: Equatable, Sendable {
  var least = 0
  var most = maxSize
  var average: Double?
  var refusal: String?
  /// How its sizes are named where one is refused.
  var words = SizeWords.sizes

  /// Sized from `lower` to `upper`, either unsaid, written as `written`. An unsaid upper bound is
  /// 100 or twice the lower, whichever is more, so `atLeast: 500` still varies.
  func of(lower: Int?, upper: Int?, written: String) -> Sizing {
    var sized = self
    let least = lower ?? 0
    let most = upper ?? (least > Int.max / 2 ? .max : Swift.max(2 * least, maxSize))
    if least < 0 || most < 0 {
      sized.refusal =
        refusal
        ?? "proptastic: \(written) has no \(words.noun)s, because a \(words.noun) is 0 or more."
    } else if least > most {
      sized.refusal =
        refusal ?? """
          proptastic: \(written) has no \(words.noun)s, because \(least) is above \(most).
          Swap the bounds, or drop one:
            \(words.word)(atLeast: \(most), atMost: \(least))
          """
    } else {
      (sized.least, sized.most) = (least, most)
    }
    return sized
  }

  /// Sized by `range`, refused as written where it holds no size.
  func of(_ range: WrittenRange<Int>) -> Sizing {
    let word = { (range: WrittenRange<Int>) in "\(words.word)(\(range))" }
    let holds = { (range: WrittenRange<Int>) in range.holds(least: 0, most: .max) { end in end - 1 }
    }
    let kind = "\(words.noun)s"
    if let refused = range.refusal(holds: holds, noun: words.noun, as: word, of: kind) {
      var sized = self
      sized.refusal = refusal ?? refused
      return sized
    }
    let upper = range.end.map { end in range.inclusive ? end : end - 1 }
    return of(lower: range.start, upper: upper, written: word(range))
  }

  /// At least one element.
  func nonEmpty() -> Sizing {
    var sized = self
    sized.least = Swift.max(least, 1)
    sized.most = Swift.max(most, 1)
    return sized
  }

  /// About `average` elements on average, within the bounds; refused unless it's 0 or more and
  /// finite.
  func averaging(_ average: Double) -> Sizing {
    var sized = self
    if average >= 0 && average.isFinite {
      sized.average = average
    } else {
      sized.refusal =
        refusal
        ?? "proptastic: \(words.average)() needs a \(words.noun) of 0 or more, not \(average)."
    }
    return sized
  }

  /// The chance of one more element past the least: 7 in 8, or what the average needs. Each
  /// element past the least is one more flag, so the extra is geometric, its mean `p / (1 - p)`.
  var more: Double {
    guard let average else { return moreChance }
    let extra = Swift.max(average - Double(least), 0)
    return extra / (extra + 1)
  }
}

/// A collection's domain: `ofSize`, `nonEmpty` and `averageSize` are the same on each.
public protocol SizedDomain: Domain {
  /// Its least and most elements, and its average size.
  var sizing: Sizing { get }

  /// This domain, sized as `sizing` says: what the size words return.
  func resized(_ sizing: Sizing) -> Self
}

extension SizedDomain {
  /// Exactly `count` elements.
  ///
  /// ```swift
  /// await forAll(lists(booleans()).ofSize(8)).check { bits in #expect(bits.count == 8) }
  /// ```
  public func ofSize(_ count: Int) -> Self {
    resized(sizing.of(lower: count, upper: count, written: "ofSize(\(count))"))
  }

  /// `count` or more elements (S3): at most 100 or twice `count`, whichever is more.
  public func ofSize(atLeast count: Int) -> Self {
    resized(sizing.of(lower: count, upper: nil, written: "ofSize(atLeast: \(count))"))
  }

  /// `count` or fewer elements (S3).
  public func ofSize(atMost count: Int) -> Self {
    resized(sizing.of(lower: nil, upper: count, written: "ofSize(atMost: \(count))"))
  }

  /// From `least` to `most` elements (S3): `.ofSize(atLeast: 1, atMost: 50)`.
  public func ofSize(atLeast least: Int, atMost most: Int) -> Self {
    let written = "ofSize(atLeast: \(least), atMost: \(most))"
    return resized(sizing.of(lower: least, upper: most, written: written))
  }

  /// As many elements as `range` holds, with its Swift meaning: `.ofSize(1...50)`.
  public func ofSize(_ range: ClosedRange<Int>) -> Self {
    sized(WrittenRange(start: range.lowerBound, end: range.upperBound, inclusive: true))
  }

  /// As many elements as `range` holds: `.ofSize(0..<10)`.
  public func ofSize(_ range: Range<Int>) -> Self {
    sized(WrittenRange(start: range.lowerBound, end: range.upperBound, inclusive: false))
  }

  /// `range`'s start or more elements: `.ofSize(2...)`.
  public func ofSize(_ range: PartialRangeFrom<Int>) -> Self {
    sized(WrittenRange(start: range.lowerBound, end: nil, inclusive: true))
  }

  /// Up to `range`'s end: `.ofSize(...8)`.
  public func ofSize(_ range: PartialRangeThrough<Int>) -> Self {
    sized(WrittenRange(start: nil, end: range.upperBound, inclusive: true))
  }

  /// Up to just before `range`'s end: `.ofSize(..<8)`.
  public func ofSize(_ range: PartialRangeUpTo<Int>) -> Self {
    sized(WrittenRange(start: nil, end: range.upperBound, inclusive: false))
  }

  /// Sized by `range`, refused as written where it holds no size.
  private func sized(_ range: WrittenRange<Int>) -> Self {
    resized(sizing.of(range))
  }

  /// At least one element.
  ///
  /// ```swift
  /// await forAll(lists(integers(Int.self)).nonEmpty()).check { xs in #expect(xs.min() != nil) }
  /// ```
  public func nonEmpty() -> Self {
    resized(sizing.nonEmpty())
  }

  /// About `average` elements on average, within the bounds: `lists(integers()).averageSize(20)`.
  /// Without it, a collection is its least size and about 7 more. The most still cuts a draw
  /// off, so an average near it comes out a little smaller.
  ///
  /// ```swift
  /// await forAll(lists(integers(Int.self)).averageSize(50)).check { xs in
  ///   #expect(Set(xs).count <= xs.count)
  /// }
  /// ```
  public func averageSize(_ average: Double) -> Self {
    resized(sizing.averaging(average))
  }
}
