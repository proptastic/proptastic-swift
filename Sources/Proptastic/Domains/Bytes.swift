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
///
/// ``Bytes/inBase64()`` and ``Bytes/inHex()`` draw the bytes as text, encoded from the bytes drawn,
/// so a shrink stays canonical.
///
/// ```swift
/// await forAll(bytes()).check { data in
///   if let text = String(validating: data, as: UTF8.self) { #expect(Array(text.utf8) == data) }
/// }
/// ```
public func bytes() -> Bytes {
  Bytes(sizing: Sizing())
}

/// Byte strings: made by `bytes()`.
public struct Bytes: SizedDomain, Refusing {
  /// Its least and most bytes, and its average size.
  public let sizing: Sizing

  var refusal: String? { sizing.refusal }

  /// In a byte string's span: whether it's an edge, then the edge or each byte in its own span,
  /// from its flag where it has one. An edge says the choices the plain path draws it from, so it
  /// shrinks as the same bytes drawn plainly would.
  public func draw(_ source: Source) -> [UInt8] {
    let span = source.open(.bytes)
    defer { source.close(span) }
    let itself = source.measured.sizing()
    let drawn = bytes(source)
    source.measured.sized(itself, .bytes, drawn.count)
    return drawn
  }

  /// The edge, or the bytes drawn plainly.
  private func bytes(_ source: Source) -> [UInt8] {
    let mark = source.mark
    guard source.edge(bytesEdgeChance) else { return plain(source) }
    let edge = edge(source)
    source.plainly(
      from: mark, source.checked(self, draws: edge, from: plainChoices(of: edge), same: ==))
    return edge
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
      drawn.append(byte(source, from: source.mark))
    }
    while drawn.count < sizing.most {
      let flag = source.mark
      guard source.flag(sizing.more) else { break }
      drawn.append(byte(source, from: flag))
    }
    return drawn
  }

  /// One byte, in an element's span from `from`.
  private func byte(_ source: Source, from: Int) -> UInt8 {
    let element = source.open(.element, from: from)
    defer { source.close(element) }
    return UInt8(source.choice(0xFF))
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

extension Bytes: PlainChoosing {
  /// No edge, then each byte, past the least each after a flag, then the end's flag short of the
  /// most; nil for a size outside the bounds.
  func plainChoices(of bytes: [UInt8]) -> [UInt64]? {
    guard (sizing.least...sizing.most).contains(bytes.count) else { return nil }
    var choices: [UInt64] = [0]
    for (index, byte) in bytes.enumerated() {
      if index >= sizing.least { choices.append(1) }
      choices.append(UInt64(byte))
    }
    if bytes.count < sizing.most { choices.append(0) }
    return choices
  }
}
