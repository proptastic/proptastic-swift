extension Search {
  /// A value the code compared: its bits, and the comparison's width in bytes.
  struct Compared: Hashable, Sendable {
    let bits: UInt64
    let width: Int

    /// The bits a value `width` bytes wide leaves unused in a 64-bit word.
    private var unused: UInt64 { UInt64(64 - 8 * min(max(width, 1), 8)) }

    /// The value with its bytes the other way round, at its width.
    var swapped: Compared {
      Compared(bits: bits.byteSwapped >> unused, width: width)
    }

    /// The value read signed at its width.
    var signed: Int64 {
      Int64(bitPattern: bits << unused) >> unused
    }

    /// The value read unsigned at its width.
    var unsigned: UInt64 {
      (bits << unused) >> unused
    }

    /// The value and its width as one number, its bits then its width, which orders values as
    /// the other editions do.
    var order: UInt128 { UInt128(bits) << 8 | UInt128(width) }

    init(bits: UInt64, width: Int) {
      self.bits = bits
      self.width = width
    }

    /// The value whose `order` is `order`.
    init(order: UInt128) {
      self.init(bits: UInt64(truncatingIfNeeded: order >> 8), width: Int(order & 0xFF))
    }
  }

  /// The values a search's inputs were compared with (decision 71): the integers and switch cases
  /// the covered code compared, each counted across inputs, at most `most` of them. One input in
  /// three a search makes takes one of the `top` most compared, as written or byte-swapped at the
  /// comparison's width, as optimised code compares a word it read big-endian with the constant
  /// swapped. It goes into an integer's choice as the choice that draws it, else into a choice
  /// whose bound holds it, or, negative at its width, in two's complement into a choice 8, 16, 32
  /// or 64 bits wide.
  struct Comparisons {
    /// The values kept at most; past it, the least compared go.
    static let most = 4_096

    /// How many of the most compared values a change picks among.
    static let top = 16

    /// Each value compared, by its `order`, and in how many inputs.
    private var counts: [UInt128: Int] = [:]

    var isEmpty: Bool { counts.isEmpty }

    /// How many inputs compared `value`; nil once it's gone, or before it's come.
    func count(of value: Compared) -> Int? {
      counts[value.order]
    }

    /// How many values it keeps.
    var kept: Int { counts.count }

    /// Counts what one input's comparisons kept, each value once, the lowest first: the constant
    /// a comparison with one was made with, else both sides. A constant the code compares with
    /// comes up input after input while the input's own side changes, so the most compared are
    /// worth most. A comparison of a value with itself waits for nothing, and keeps nothing: a
    /// length checked against the length it is would otherwise come up every input and push out
    /// the values a branch waits for.
    mutating func add(_ compares: [Compare]) {
      var values: Set<UInt128> = []
      for compare in compares where compare.width > 0 && compare.left != compare.right {
        values.insert(Compared(bits: compare.left, width: compare.width).order)
        if !compare.constant {
          values.insert(Compared(bits: compare.right, width: compare.width).order)
        }
      }
      for value in values.sorted() {
        counts[value, default: 0] += 1
        if counts.count > Self.most { dropLeast() }
      }
    }

    /// Drops the least compared value, the lowest of those compared as few times.
    private mutating func dropLeast() {
      let fewest = counts.values.min()
      let lowest = counts.filter { $0.value == fewest }.keys.min()
      if let lowest { counts[lowest] = nil }
    }

    /// The `top` most compared values, the most first, then the lowest.
    var ranked: [Compared] {
      let byCount = Dictionary(grouping: counts, by: \.value)
      let groups = byCount.keys.sorted().reversed().compactMap { byCount[$0] }
      let ordered = groups.flatMap { group in group.map(\.key).sorted() }
      return ordered.prefix(Self.top).map(Compared.init(order:))
    }

    /// `from` with one of the most compared values put in, as written or byte-swapped, where it
    /// fits; as it was when none fits.
    func put(into from: Input, _ random: inout Splittable) -> Input {
      let ranked = self.ranked
      guard !ranked.isEmpty else { return from }
      var value = ranked[random.place(below: ranked.count)]
      // A byte swapped is itself, so it's as likely either way.
      if random.below(2) == 0 { value = value.swapped }
      let fits = (0..<from.count).compactMap { index in
        Self.fitted(value, from, at: index).map { choice in (index, choice) }
      }
      guard !fits.isEmpty else { return from }
      let (index, choice) = fits[random.place(below: fits.count)]
      return from.with(index, value: choice)
    }

    /// `value` as the choice at `index` of `input`: the choice that draws it where an integer was
    /// drawn there, else as `raw` has it.
    static func fitted(_ value: Compared, _ input: Input, at index: Int) -> UInt64? {
      guard let whole = input.encodings[index] else {
        return raw(value, bound: input.choices[index].bound)
      }
      return whole.choice(compared: value)
    }

    /// `value` as a choice of `bound`: as it is where the bound holds it, or, negative at its
    /// width, in two's complement where the choice is 8, 16, 32 or 64 bits wide and holds it so:
    /// an `Int32` compared with -54, `0xFFFF_FFCA`, goes into a byte's choice as `0xCA`. Nil where
    /// it can't be, and for a flag's choice.
    static func raw(_ value: Compared, bound: UInt64) -> UInt64? {
      if bound == 1 { return nil }
      if value.bits <= bound { return value.bits }
      let signed = value.signed
      guard signed < 0 else { return nil }
      let widths = [8, 16, 32, 64].filter { bits in
        UInt64.max >> (64 - bits) == bound && signed >= Int64.min >> (64 - bits)
      }
      return widths.isEmpty ? nil : UInt64(bitPattern: signed) & bound
    }
  }
}

extension Whole {
  /// The one choice that draws the number whose bits a comparison `width` bytes wide saw, read as
  /// a signed number, else as an unsigned one: so 1,000 is choice 1,999 of an `Int32`'s range and
  /// -54 a byte's 0xCA. Nil where neither reading is in the range, or it takes two choices.
  func choice(compared value: Search.Compared) -> UInt64? {
    let readings = [Int128(value.signed), Int128(value.unsigned)]
    return readings.lazy.compactMap { number in
      self.key(of: number).flatMap(self.choices(of:)).flatMap { $0.count == 1 ? $0[0] : nil }
    }.first
  }
}
