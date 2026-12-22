/// A part of a replay to draw afresh: the span labelled `label`, `depth` spans deep, that opens at
/// the replay's choice `from` and ends before its choice `to`, drawn from a stream of its own,
/// `seed`'s, or as the simplest value it draws, every choice 0, where there's no seed. So the
/// explain phase can ask whether a part of a value mattered, a field of a struct or an element of
/// an array, as it asks of a whole draw (decision 192), with every other part held as shrinking
/// left it, however many choices the part drawn afresh takes.
struct Hole: Equatable {
  let from: Int
  let to: Int
  let label: Label
  let depth: Int
  var seed: UInt64?
}

/// The part a replay is drawing afresh: its span, where the replay goes on once it ends, and the
/// replay's choices.
struct InsideHole {
  let span: Int
  let resume: Int
  let choices: [Choice]
}

extension Source {
  /// Choices read back from `choices`, as `spanned` reads them, but each of `holes` drawn afresh
  /// where its span opens, and the replay going on after the span's own choices once it closes.
  static func holed(_ choices: [Choice], _ holes: [Hole]) -> Source {
    let source = spanned(choices)
    source.holes = holes
    return source
  }

  /// Starts drawing afresh if `span`, labelled `label`, opening at the choice `from`, is one of
  /// the holes: from the place it opens, as replayed, as deep as the hole says.
  func openHole(_ span: Int, _ label: Label, from: Int) {
    guard inside == nil, case .replay(let choices, let next) = origin else { return }
    // The replay reads its choice `next` next, as the draw's `mark`: so `from` is the replay's
    // choice this far back from it.
    let at = next - (mark - from)
    let matches = { (hole: Hole) in
      hole.from == at && hole.label == label && hole.depth == self.depth(span)
    }
    guard let place = holes.firstIndex(where: matches) else { return }
    let hole = holes.remove(at: place)
    origin = hole.seed.map { seed in .random(SplitMix64(seed: seed)) } ?? .replay([], next: 0)
    inside = InsideHole(span: span, resume: hole.to, choices: choices)
  }

  /// Goes back to the replay, after the part's own choices, once the part drawn afresh has ended.
  func closeHole(_ closed: Bool) {
    guard let hole = inside, closed else { return }
    origin = .replay(hole.choices, next: hole.resume)
    inside = nil
  }
}
