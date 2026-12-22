/// Mixed into the run's seed for the fresh draws' streams: Java's and Rust's constant.
let explainKey: UInt64 = 0x9E37_79B9_7F4A_7C15

/// A shrunk failure, as which of its draws mattered is told: its choices, the seed of the run that
/// found it, and how it failed.
struct Explained {
  var choices: Choices
  var seed: Seed
  var fault: Fault
}

extension Property {
  /// The places of the draws of `shrunk` that fail whatever their value, in order (decision 60):
  /// each draw in turn drawn as its simplest value (decision 197), then afresh `redraws` times,
  /// the others held at the choices shrinking left them, each draw's fresh values from a stream
  /// of its own keyed on the run's seed.
  func failsForAny(
    _ shrunk: Explained, redraws: Int, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> [Int] {
    guard redraws > 0 else { return [] }
    let held = segments(of: shrunk.choices)
    var free: [Int] = []
    for place in held.indices {
      let stream = redrawStream(shrunk.seed, place: place)
      let redrawing = Redrawing(held: held, place: place, stream: stream, count: redraws)
      if await alwaysFails(redrawing, as: shrunk.fault, run, body) { free.append(place) }
    }
    return free
  }

  /// Whether the check fails as `fault` does on every counted try of `redrawing`, its simplest
  /// value's and each fresh one's, at least half of `count` counted: a try a filter or an
  /// assumption rejects isn't counted.
  private func alwaysFails(
    _ redrawing: Redrawing, as fault: Fault, _ run: Run,
    _ body: @escaping (repeat each Value) throws -> Void
  ) async -> Bool {
    var redrawing = redrawing
    var counted = 0
    // The draw's simplest value first, which shrinking passed by where it could, then fresh ones.
    for attempt in 0...redrawing.count {
      let sources = attempt == 0 ? redrawing.simplest() : redrawing.next()
      let input = drawing(Apart(sources))
      guard sources.allSatisfy({ $0.rejected == nil }) else { continue }
      switch await run.attempt(nil, { try body(repeat each input) }) {
      case .discarded: continue
      case .failed(let failed) where failed.same(fault): counted += 1
      default: return false
      }
    }
    return counted >= (redrawing.count + 1) / 2
  }

  /// Each draw's own choices in `choices`, in order.
  func segments(of choices: Choices) -> [Choices] {
    let source = Source.replay(choices)
    let apart = Apart([source])
    _ = drawing(apart)
    let drawn = source.choices.choices
    let ends = apart.starts.dropFirst() + [drawn.count]
    return zip(apart.starts, ends).map { start, end in Choices(Array(drawn[start..<end])) }
  }

  /// The draws at `places` as a failure names them: by the name `.named(…)` gave it, else which
  /// of how many, `value 2 of 3`, or `the value` where there's one draw (decision 187).
  func named(_ places: [Int]) -> [String] {
    places.map { place in drawName(place, of: names) }
  }
}

/// The draw at `place`, of the draws `names` names, as a failure says it: by its name, else which
/// of how many, `value 2 of 3`, or `the value` where there's one draw (decision 187).
func drawName(_ place: Int, of names: [String?]) -> String {
  let named = place < names.count ? names[place] : nil
  return named ?? (names.count <= 1 ? "the value" : "value \(place + 1) of \(names.count)")
}

/// The `!` line saying how to name a draw of those `names` names that has no name, which the
/// counterexample shows bare: the first of them at the places `free`, those `fails for any:` names,
/// else the first of all; nil for one draw, nothing to tell it from, or where every draw has a
/// name (decision 187).
func unnamedWarning(_ names: [String?], free: [Int] = []) -> String? {
  let unnamed = names.indices.filter { place in names[place] == nil }
  guard names.count > 1, let first = unnamed.first else { return nil }
  let place = free.first { place in unnamed.contains(place) } ?? first
  return drawName(place, of: names) + " has no name: name its domain with .named(\"…\")"
}

/// The stream the draw at `place` is drawn afresh from, its own, keyed on the run's `seed`.
func redrawStream(_ seed: Seed, place: Int) -> SplitMix64 {
  SplitMix64(seed: mixed(seed.value ^ explainKey) &+ UInt64(place))
}

/// One draw drawn as its simplest value, then afresh, `count` times, from `stream`, the others
/// held at their choices.
struct Redrawing {
  /// Each draw's choices, as shrinking left them.
  let held: [Choices]
  /// Which draw is drawn afresh.
  let place: Int
  var stream: SplitMix64
  let count: Int

  /// The sources of the simplest value's try: each draw's held choices, but every choice 0 for
  /// `place`. It takes nothing from `stream`, so the fresh tries draw as they did before.
  func simplest() -> [Source] {
    var sources = held.map(Source.replay)
    sources[place] = .replay([Choice]())
    return sources
  }

  /// The sources of the next try: each draw's held choices, but a fresh one for `place`.
  mutating func next() -> [Source] {
    var sources = held.map(Source.replay)
    sources[place] = .random(stream.next())
    return sources
  }
}
