/// How often a byte string is one of its edges, at random.
let bytesEdgeChance = 1.0 / 8

/// The edges after the least size's zero bytes, all zero and all 0xFF: the invalid UTF-8 a decoder
/// must refuse, in the contract's order (decision 148). An overlong `/`; the surrogate U+D800
/// encoded as if it were a character; a euro sign cut short; a continuation byte with nothing
/// before it; the byte-order mark, valid but a character before the first to a reader that doesn't
/// strip it; and a code point past U+10FFFF.
let invalidUTF8: [[UInt8]] = [
  [0xC0, 0xAF], [0xED, 0xA0, 0x80], [0xE2, 0x82], [0x80], [0xEF, 0xBB, 0xBF],
  [0xF4, 0x90, 0x80, 0x80],
]

/// Byte strings, `[UInt8]`, shortest first: `bytes()`, `bytes().ofSize(atMost: 64)`. Each byte is
/// from 0x00, the simplest, to 0xFF, the ends drawn often; one try in 8 is an edge, empty, all
/// zero or all 0xFF, or the invalid UTF-8 a decoder must refuse: an overlong `/`, `C0 AF`; an
/// encoded surrogate, `ED A0 80`; a cut sequence, `E2 82`; a stray continuation byte, `80`; the
/// byte-order mark, `EF BB BF`; and past U+10FFFF, `F4 90 80 80`, each where the size allows it.
///
/// It draws as `lists(integers(UInt8.self))` draws, a flag before each byte past the least, after
/// one choice more, `0/0`, that says it's no edge: `[0x00, 0xff]` is
/// `0/0 1/1 0/255 1/1 255/255 0/1`.
public func bytes() -> Bytes {
  Bytes(sizing: Sizing())
}

/// Byte strings: made by `bytes()`.
public struct Bytes: SizedDomain, Refusing {
  /// Its least and most bytes, and its average size.
  public let sizing: Sizing

  var refusal: String? { sizing.refusal }

  /// Whether it's an edge, then the edge or each byte.
  public func draw(_ source: Source) -> [UInt8] {
    source.edge(bytesEdgeChance) ? edge(source) : plain(source)
  }

  /// These byte strings, sized as `sizing` says.
  public func resized(_ sizing: Sizing) -> Self {
    Bytes(sizing: sizing)
  }

  /// The bytes drawn after the edge's choice: the least, then each past it after a flag, ended by
  /// a 0 short of the most.
  private func plain(_ source: Source) -> [UInt8] {
    var drawn: [UInt8] = []
    while drawn.count < sizing.least {
      drawn.append(UInt8(source.choice(0xFF)))
    }
    while drawn.count < sizing.most && source.flag(sizing.more) {
      drawn.append(UInt8(source.choice(0xFF)))
    }
    return drawn
  }

  /// An edge, by one even choice over those the size allows: the least size's zero bytes; a size
  /// drawn as the plain path draws one, all zero or all 0xFF; or a fixed edge.
  private func edge(_ source: Source) -> [UInt8] {
    let fixed = invalidUTF8.filter { edge in (sizing.least...sizing.most).contains(edge.count) }
    let kind = Int(source.even(UInt64(2 + fixed.count)))
    if kind > 2 {
      return fixed[kind - 3]
    }
    if kind == 0 {
      return Array(repeating: 0, count: sizing.least)
    }
    var size = sizing.least
    while size < sizing.most && source.flag(sizing.more) {
      size += 1
    }
    return Array(repeating: kind == 1 ? 0 : 0xFF, count: size)
  }
}
