/// The choice sequence a try draws from. Every domain asks its source for choices, unsigned whole
/// numbers up to a bound, and for nothing else: so the choices replay a try exactly, a shrinker
/// can work on the numbers without knowing the domains, and the files keep one text for any input
/// (`counterexamples.choices` in the contract). A choice of 0 is always the simplest value a
/// domain draws: a list's end, a number's 0. It is also the handle a custom domain draws with:
/// `domain { source in Trade(quantity: source.draw(quantities)) }`.
public final class Source {
  /// Where a try's choices come from.
  private enum Origin {
    /// Drawn afresh, leaning to small values and the largest, where bugs live.
    case random(SplitMix64)
    /// Read back from choices a try drew, each clamped to the bound it's drawn under now, then 0.
    case replay([Choice], next: Int)
  }

  private var origin: Origin
  private var drawn: [Choice] = []

  /// Fresh choices from `seed`: the same seed draws the same choices.
  static func random(_ seed: UInt64) -> Source {
    Source(origin: .random(SplitMix64(seed: seed)))
  }

  /// Choices read back from `choices`, as a saved counterexample or a corpus entry replays them. A
  /// value past the bound it's drawn under now is clamped to that bound, and every choice past the
  /// last is 0, so choices from older domains still draw an input.
  static func replay(_ choices: Choices) -> Source {
    Source(origin: .replay(choices.choices, next: 0))
  }

  private init(origin: Origin) {
    self.origin = origin
  }

  /// A value of `domain`, drawn from this try's choices.
  public func draw<D: Domain>(_ domain: D) -> D.Value {
    domain.draw(self)
  }

  /// The choices drawn so far, each with its bound.
  var choices: Choices { Choices(drawn) }

  /// A choice in `0...bound`. Drawn at random it is the bound one time in 16; else up to 3, up to
  /// 255, or any, each a third of the rest.
  func choice(_ bound: UInt64) -> UInt64 {
    let value: UInt64
    switch origin {
    case .random(var random):
      value = leaning(&random, bound)
      origin = .random(random)
    case .replay(let choices, let next):
      value = replayed(choices, next, bound)
    }
    return record(value, bound)
  }

  /// A choice in `0...bound` that, drawn at random, is as likely to be any one as another: for
  /// picking among equals, where leaning to small ones would weigh the first more. It's kept as
  /// any choice is, so it replays and shrinks the same way.
  func even(_ bound: UInt64) -> UInt64 {
    let value: UInt64
    switch origin {
    case .random(var random):
      value = random.upTo(bound)
      origin = .random(random)
    case .replay(let choices, let next):
      value = replayed(choices, next, bound)
    }
    return record(value, bound)
  }

  /// A choice of 0 or 1, kept as `1/1` or `0/1`: drawn at random, true with chance `chance`.
  func flag(_ chance: Double) -> Bool {
    let value: UInt64
    switch origin {
    case .random(var random):
      value = random.unit() < chance ? 1 : 0
      origin = .random(random)
    case .replay(let choices, let next):
      value = replayed(choices, next, 1)
    }
    return record(value, 1) == 1
  }

  /// The next replayed value, clamped to `bound`; 0 once the choices run out. Moves past it.
  private func replayed(_ choices: [Choice], _ next: Int, _ bound: UInt64) -> UInt64 {
    origin = .replay(choices, next: next + 1)
    return next < choices.count ? min(choices[next].value, bound) : 0
  }

  private func record(_ value: UInt64, _ bound: UInt64) -> UInt64 {
    drawn.append(Choice(value: value, bound: bound))
    return value
  }
}

/// The bound one time in 16; else uniform up to 3, 255 or the bound, each a third of the rest.
private func leaning(_ random: inout SplitMix64, _ bound: UInt64) -> UInt64 {
  let bucket = random.next() % 16
  if bucket == 0 { return bound }
  let most: UInt64 = [3, 255, .max][Int(bucket % 3)]
  return random.upTo(min(most, bound))
}
