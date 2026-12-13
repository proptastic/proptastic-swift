/// The characters one part of a pattern draws one of: a literal's one, a class's, or `.`'s every
/// character but the line ends (decision 42). A small class draws each as likely as another, the
/// simplest in strings' order first; one that holds most of Unicode, such as `.` or `[^"]`, draws a
/// character as `strings()` does and takes the first it holds from there in strings' order; any
/// other draws evenly by code point.
struct PatternClass {
  /// A class this small is drawn evenly from its characters, simplest first.
  static let listedMost: UInt64 = 4096

  /// A class this large holds most of Unicode, so it leans as `strings()` does.
  static let mostOfUnicode: UInt64 = UInt64(ScalarSet.last) / 2

  /// How a class draws, by its size.
  enum Drawing {
    /// Its characters, simplest first, one even choice among them.
    case listed([Unicode.Scalar])
    /// Its places in strings' order, as ranges in order: a character drawn as strings draw one,
    /// then the first held at or after it.
    case leaning([ClosedRange<UInt64>])
    /// Its characters by code point, one choice up to its size less one.
    case byCodePoint(ScalarSet, size: UInt64)
  }

  /// How it draws.
  let drawing: Drawing

  /// The characters of `set`, which holds at least one.
  init(_ set: ScalarSet) {
    let size = set.size
    if size <= Self.listedMost {
      drawing = .listed(Self.simplestFirst(set))
    } else if size >= Self.mostOfUnicode {
      drawing = .leaning(Self.places(of: set))
    } else {
      drawing = .byCodePoint(set, size: size)
    }
  }

  /// One character of the class.
  func draw(_ source: Source) -> Unicode.Scalar {
    switch drawing {
    case .listed(let listed):
      return listed[Int(source.even(UInt64(listed.count - 1)))]
    case .leaning(let places):
      let place = StringOrder.place(of: CodePoints.all.scalar(source))
      let held =
        places.first { range in range.upperBound >= place }.map { range in
          max(range.lowerBound, place)
        } ?? places[0].lowerBound
      return StringOrder.scalar(at: held)
    case .byCodePoint(let set, let size):
      return Self.scalar(in: set, at: source.choice(size - 1))
    }
  }

  /// The characters of `set`, simplest first: in strings' order.
  private static func simplestFirst(_ set: ScalarSet) -> [Unicode.Scalar] {
    let places = set.ranges.flatMap { range in range.map(StringOrder.place(ofPoint:)) }
    return places.sorted().map(StringOrder.scalar(at:))
  }

  /// The places in strings' order of `set`'s characters, as ranges in order: printable ASCII and
  /// the controls each a place of its own, as the order shuffles them, and the rest by code point,
  /// as the order keeps them.
  private static func places(of set: ScalarSet) -> [ClosedRange<UInt64>] {
    var places: [ClosedRange<UInt64>] = []
    for range in set.ranges {
      let lowEnd = min(range.upperBound, 0x7F)
      if range.lowerBound <= lowEnd {
        places += (range.lowerBound...lowEnd).map { point in
          StringOrder.place(ofPoint: point)...StringOrder.place(ofPoint: point)
        }
      }
      let highStart = max(range.lowerBound, 0x80)
      if highStart <= range.upperBound {
        places.append(
          StringOrder.place(ofPoint: highStart)...StringOrder.place(ofPoint: range.upperBound))
      }
    }
    return places.sorted { left, right in left.lowerBound < right.lowerBound }
  }

  /// The character at `index` in `set`, by code point.
  private static func scalar(in set: ScalarSet, at index: UInt64) -> Unicode.Scalar {
    var index = index
    var range = 0
    while index >= UInt64(set.ranges[range].count) {
      index -= UInt64(set.ranges[range].count)
      range += 1
    }
    return ScalarSet.scalar(set.ranges[range].lowerBound + UInt32(index))
  }
}
