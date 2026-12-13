extension Decimals {
  /// What a draw needs, worked out from what a domain keeps: the unscaled values at each number
  /// of places from the fewest that has any, as a range with values at some places has them at
  /// every place after, on a finer grid.
  struct Shape {
    let low: End?
    let high: End?
    let places: Int
    /// The fewest places with a value in the range.
    let fewest: Int
    let unscaled: [Whole]

    /// Every decimal of up to 10 places whose unscaled value fits 64 bits: what a refused domain
    /// keeps, as it never draws.
    static let unbounded = Shape(
      low: nil, high: nil, places: defaultPlaces, fewest: 0,
      unscaled: Array(repeating: signed(Int128(Int64.min), Int128(Int64.max)), count: 11))

    private init(low: End?, high: End?, places: Int, fewest: Int, unscaled: [Whole]) {
      self.low = low
      self.high = high
      self.places = places
      self.fewest = fewest
      self.unscaled = unscaled
    }

    /// The shape of `kept`, a domain written as `said`: refused for places a `Decimal` can't hold,
    /// a bound past 64 bits at some places, or no value.
    init(_ kept: Kept, said: String) throws(Refused) {
      guard (0...mostPlaces).contains(kept.places) else {
        throw Refused(
          reason: "proptastic: \(said) draws from 0 to 128 places, the most a Decimal holds")
      }
      var atEach: [Whole] = []
      var fewest: Int?
      for scale in 0...kept.places {
        if let whole = try unscaledAt(scale, kept, said) {
          fewest = fewest ?? scale
          atEach.append(whole)
        }
      }
      guard let fewest else {
        throw Refused(
          reason: "proptastic: \(said) has no values with at most \(kept.places) places")
      }
      self.init(
        low: kept.low, high: kept.high, places: kept.places, fewest: fewest, unscaled: atEach)
    }

    /// The edge flag, an edge's kind, the places, then the unscaled value's index; then, for a tie
    /// further along, its place.
    func draw(_ source: Source) -> Scaled {
      let edge = source.edge(calendarEdgeShare)
      let kind = edge ? source.even(edgeKinds - 1) : 0
      let more = Int(source.choice(UInt64(places - fewest)))
      let unscaled = Int128(bitPattern: self.unscaled[more].draw(source) ^ signBit)
      let drawn = Scaled(unscaled: unscaled, scale: fewest + more)
      guard edge else { return drawn }
      // A tie further along takes its place, from two past the value's own to the most, the
      // nearest first; where there's none, the value drawn is the edge.
      let nearest = drawn.scale + 2
      let further =
        kind == furtherTie && nearest <= places
        ? nearest + Int(source.even(UInt64(places - nearest))) : nearest
      return self.edge(kind, drawn, further).flatMap { edge in held(edge) ? edge : nil } ?? drawn
    }

    /// The edge of kind `kind` made from `drawn`, nil past 128 bits.
    func edge(_ kind: UInt64, _ drawn: Scaled, _ further: Int) -> Scaled? {
      let (unscaled, scale) = (drawn.unscaled, drawn.scale)
      let tie = unscaled * 10 + 5
      switch kind {
      case 0: return Scaled(unscaled: 0, scale: places)
      case 1: return Scaled(unscaled: tie, scale: scale + 1)
      case 2: return Scaled(unscaled: unscaled, scale: places)
      case 3: return Scaled(unscaled: unscaled * 10, scale: scale + 1)
      case furtherTie:
        return shifted(unscaled, further - scale).map { digits in
          Scaled(unscaled: digits + 5, scale: further)
        }
      case 5:
        return shifted(tie, places - scale - 1).map { digits in
          Scaled(unscaled: digits - 1, scale: places)
        }
      case 6: return Scaled(unscaled: -tie, scale: scale + 1)
      default: return Scaled(unscaled: unscaled * 100, scale: 0)
      }
    }

    /// Whether `value` is one this domain draws: within its places and bounds, its unscaled value
    /// in 64 bits.
    func held(_ value: Scaled) -> Bool {
      guard Int64(exactly: value.unscaled) != nil && value.scale <= places else { return false }
      let decimal = value.decimal
      let above = low.map { low in low.inclusive ? decimal >= low.value : decimal > low.value }
      let below = high.map { high in high.inclusive ? decimal <= high.value : decimal < high.value }
      return above != false && below != false
    }
  }
}

/// `value` with `places` more digits, nil for fewer than none or past 128 bits.
private func shifted(_ value: Int128, _ places: Int) -> Int128? {
  guard places >= 0, let factor = power(places) else { return nil }
  let (digits, overflow) = value.multipliedReportingOverflow(by: factor)
  return overflow ? nil : digits
}

/// The unscaled values at `scale` the bounds of `kept` allow, nil when there are none. Refused
/// when one needs more than 64 bits: a choice holds no more.
private func unscaledAt(_ scale: Int, _ kept: Decimals.Kept, _ said: String) throws(Refused)
  -> Whole?
{
  let least = kept.low?.scaled(scale, lower: true) ?? Int128(Int64.min)
  let most = kept.high?.scaled(scale, lower: false) ?? Int128(Int64.max)
  guard least <= most else { return nil }
  guard Int64(exactly: least) != nil && Int64(exactly: most) != nil else {
    throw Refused(
      reason: "proptastic: \(said) needs an unscaled value past 64 bits at \(scale) places, the "
        + "most one choice holds: bound it within ±9,223,372,036,854,775,807 at that scale, or "
        + "draw fewer places")
  }
  return signed(least, most)
}

/// The signed whole numbers from `least` to `most`, from 0 outwards.
func signed(_ least: Int128, _ most: Int128) -> Whole {
  Whole(
    min: UInt128(bitPattern: least) ^ signBit, max: UInt128(bitPattern: most) ^ signBit,
    zero: signBit)
}
