/// A string's lengths, in characters as strings draw them, Unicode scalars: `ofLength`, as a
/// collection's `ofSize`.
extension Strings {
  /// Exactly `count` characters.
  ///
  /// ```swift
  /// await forAll(strings().ofLength(3)).check { code in #expect(code.unicodeScalars.count == 3) }
  /// ```
  public func ofLength(_ count: Int) -> Strings {
    lengths(lower: count, upper: count, written: "ofLength(\(count))")
  }

  /// `count` or more characters (S3): at most 100 or twice `count`, whichever is more.
  public func ofLength(atLeast count: Int) -> Strings {
    lengths(lower: count, upper: nil, written: "ofLength(atLeast: \(count))")
  }

  /// `count` or fewer characters (S3).
  public func ofLength(atMost count: Int) -> Strings {
    lengths(lower: nil, upper: count, written: "ofLength(atMost: \(count))")
  }

  /// From `least` to `most` characters (S3): `.ofLength(atLeast: 1, atMost: 8)`.
  public func ofLength(atLeast least: Int, atMost most: Int) -> Strings {
    let written = "ofLength(atLeast: \(least), atMost: \(most))"
    return lengths(lower: least, upper: most, written: written)
  }

  /// As many characters as `range` holds, with its Swift meaning: `.ofLength(1...8)`.
  public func ofLength(_ range: ClosedRange<Int>) -> Strings {
    lengths(WrittenRange(start: range.lowerBound, end: range.upperBound, inclusive: true))
  }

  /// As many characters as `range` holds: `.ofLength(0..<10)`.
  public func ofLength(_ range: Range<Int>) -> Strings {
    lengths(WrittenRange(start: range.lowerBound, end: range.upperBound, inclusive: false))
  }

  /// `range`'s start or more characters: `.ofLength(2...)`.
  public func ofLength(_ range: PartialRangeFrom<Int>) -> Strings {
    lengths(WrittenRange(start: range.lowerBound, end: nil, inclusive: true))
  }

  /// Up to `range`'s end: `.ofLength(...8)`.
  public func ofLength(_ range: PartialRangeThrough<Int>) -> Strings {
    lengths(WrittenRange(start: nil, end: range.upperBound, inclusive: true))
  }

  /// Up to just before `range`'s end: `.ofLength(..<8)`.
  public func ofLength(_ range: PartialRangeUpTo<Int>) -> Strings {
    lengths(WrittenRange(start: nil, end: range.upperBound, inclusive: false))
  }

  /// These strings, as many characters as `range` holds, refused as written where it holds none.
  private func lengths(_ range: WrittenRange<Int>) -> Strings {
    lengths { sizing in sizing.of(range) }
  }

  /// These strings, from `lower` to `upper` characters, either unsaid, written as `written`.
  private func lengths(lower: Int?, upper: Int?, written: String) -> Strings {
    lengths { sizing in sizing.of(lower: lower, upper: upper, written: written) }
  }

  /// These strings, their lengths as `resize` sizes them.
  private func lengths(_ resize: (Sizing) -> Sizing) -> Strings {
    respecified { spec in spec.sizing = resize(spec.sizing) }
  }
}
