/// How often a range's near end is drawn at random: as often as any choice is its largest.
let nearEndChance = 1.0 / 16

/// A signed type's 0, as its key: the top bit, so the least is key 0.
let signBit: UInt128 = 1 << 127

/// The widths where narrowing, overflow and doubles break, in the contract's order: each signed
/// width's most and least and one past each, each unsigned width's most and one past it, and 2^53
/// and one either side, either way (decision 149).
let widthEdges: [Int128] = [
  127, 128, -128, -129, 255, 256, 32_767, 32_768, -32_768, -32_769, 65_535, 65_536,
  2_147_483_647, 2_147_483_648, -2_147_483_648, -2_147_483_649, 4_294_967_295, 4_294_967_296,
  9_007_199_254_740_991, -9_007_199_254_740_991, 9_007_199_254_740_992, -9_007_199_254_740_992,
  9_007_199_254_740_993, -9_007_199_254_740_993,
]

/// Whole numbers in `[min, max]` from one index, each number by its key, an unsigned image of it
/// that keeps its order: index 0 is the number nearest 0, then they go outwards, the positive one
/// before the negative, 0, 1, -1, 2, -2…, until the nearer end, then on to the farther. So lowering
/// the index simplifies the number, which is all shrinking needs (Java's `Whole`).
///
/// An index fits a 64-bit choice for a range of up to 2^64 numbers, and past it takes two: so
/// every integer type from `Int8` to `UInt128` draws by the one law. At random both ends are drawn
/// often, where bugs live: the far end as every choice's largest is, and the near end as often.
struct Whole: Equatable {
  let origin: UInt128
  let near: UInt128
  let span: UInt128
  let upper: Bool
  /// Whether the keys are a signed type's, 0 keyed as the top bit, where an unsigned type's 0 is
  /// key 0.
  let signed: Bool
  /// The indices of the numbers `without` left out, in order: a draw's index steps over each, so
  /// none is drawn and a shrink never lands on one (decision 92).
  private(set) var skipped: [UInt128] = []
  /// Whether the random draw leans to the widths in range, as a whole-number domain's does
  /// (decision 149).
  private(set) var leansToWidths = false

  /// The numbers from the key `min` to the key `max`, `min` at most `max`, where `zero` is 0's.
  init(min: UInt128, max: UInt128, zero: UInt128) {
    origin = Swift.min(Swift.max(zero, min), max)
    let up = max - origin
    let down = origin - min
    near = Swift.min(up, down)
    span = up + down
    upper = up > down
    signed = zero == signBit
  }

  /// These numbers, the random draw leaning to the widths among them one try in 16 where `lean`
  /// says (decision 149): only where it lands, as each is still the plain choice its number
  /// always takes.
  func withWidths(_ lean: Bool) -> Whole {
    var whole = self
    whole.leansToWidths = lean
    return whole
  }

  /// These numbers without the keys `keys`, each left out by its index, so the rest are drawn in
  /// the same order; a key outside the range is no matter. Nil if none would be left.
  func without(_ keys: [UInt128]) -> Whole? {
    let indices = keys.compactMap(index(of:))
    let skipped = Array(Set(self.skipped + indices)).sorted()
    guard UInt128(skipped.count) <= span else { return nil }
    var whole = self
    whole.skipped = skipped
    return whole
  }

  /// One number's key. Drawn in one choice, the source keeps how this range turns a number into
  /// it, for a search's dictionary.
  func draw(_ source: Source) -> UInt128 {
    guard bound >> 64 != 0 else {
      let mark = source.mark
      let index = source.whole(self)
      source.encodings[mark] = self
      return at(past(UInt128(index)))
    }
    let near = nearEnd().map { index in (index: index, chance: nearEndChance) }
    return at(past(source.wide(bound, near: near, widths: widths())))
  }

  /// The indices, as drawn, of the widths in range that are neither end nor left out, in the
  /// contract's order: none unless `withWidths` asked for them.
  func widths() -> [UInt128] {
    leansToWidths ? widthEdges.compactMap(drawn(width:)) : []
  }

  /// Whether `widths()` has any, told by the first.
  var hasWidths: Bool {
    leansToWidths && widthEdges.contains { width in drawn(width: width) != nil }
  }

  /// The index, as drawn, of `width`, where it's in range and neither end nor left out.
  private func drawn(width: Int128) -> UInt128? {
    guard let index = key(of: width).flatMap(index(of:)), index != span, index != nearIndex
    else { return nil }
    return drawn(at: index)
  }

  /// The near end's index, before any is left out; nil where it's the origin.
  private var nearIndex: UInt128? {
    near > 0 ? (upper ? 2 * near : 2 * near - 1) : nil
  }

  /// The choices that draw the number keyed `key`: its index, in two 64-bit choices, the most
  /// significant first, when the span needs them; nil for a key outside the range or left out.
  func choices(of key: UInt128) -> [UInt64]? {
    guard let drawn = index(of: key).flatMap(drawn(at:)) else { return nil }
    return bound >> 64 == 0 ? [UInt64(drawn)] : limbs(of: drawn, count: 2)
  }

  /// The largest index a draw takes, once the left-out ones are stepped over.
  var bound: UInt128 { span - UInt128(skipped.count) }

  /// The key at `index`: the origin, then a pair either side of it for each step out, the positive
  /// first, until the near end; past it, on toward the far end.
  func at(_ index: UInt128) -> UInt128 {
    let paired = 2 * near
    if index <= paired {
      let half = index / 2
      return index % 2 == 1 ? origin + half + 1 : origin - half
    }
    let rest = index - paired
    return upper ? origin + near + rest : origin - near - rest
  }

  /// The index of the key `key`, the inverse of `at`; nil outside the range.
  func index(of key: UInt128) -> UInt128? {
    let above = key > origin
    let out = above ? key - origin : origin - key
    let index: UInt128
    if out <= near {
      index = above ? 2 * out - 1 : 2 * out
    } else if above == upper {
      // The pairs, then the rest out: at most the far end's distance from the near end.
      index = near + out
    } else {
      return nil
    }
    return index <= span ? index : nil
  }

  /// The near end's index as drawn, where it isn't the origin: the last of the pairs either side
  /// of it. One left out passes to the next number in on its side, as the far end does.
  func nearEnd() -> UInt128? {
    guard let end = nearIndex, !skipped.isEmpty else { return nearIndex }
    let inward = (0..<near).lazy.map { step in end - 2 * step }
    return inward.compactMap(drawn(at:)).first
  }

  /// The key of `number` in this range's type, nil for a negative number in an unsigned type.
  func key(of number: Int128) -> UInt128? {
    if signed {
      return UInt128(bitPattern: number) ^ signBit
    }
    return UInt128(exactly: number)
  }

  /// The index `drawn` picks once the left-out indices are stepped over.
  private func past(_ drawn: UInt128) -> UInt128 {
    var index = drawn
    for skip in skipped {
      if skip > index { break }
      index += 1
    }
    return index
  }

  /// The index a draw takes to land on `index`, once the left-out indices below it are stepped
  /// over: the inverse of `past`; nil when `index` is left out.
  private func drawn(at index: UInt128) -> UInt128? {
    var below: UInt128 = 0
    for skip in skipped {
      if skip >= index {
        return skip == index ? nil : index - below
      }
      below += 1
    }
    return index - below
  }
}
