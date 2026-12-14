/// How often a law's later value is drawn again from the choices of the one before it.
let againChance = 1.0 / 4

/// How often a law's later value is drawn near the one before it, of the draws that aren't again:
/// a quarter of all.
let nearChance = 1.0 / 3

/// The bound of a near draw's hint, 2^63 - 1: which neighbour a leaf draws, and, by bit 61,
/// whether a leaf is asked for one or a choice is moved.
let hintBound = UInt64(Int64.max)

/// The bit of a hint that, set, moves a choice instead of asking a leaf for its neighbour.
let nudgeBit: UInt64 = 61

/// The widest power of two a near draw moves a choice by.
let widestStep: UInt64 = 62

/// The names of a law's three draws, as a failure shows them.
let lawNames = ["a", "b", "c"]

/// What a law's value was drawn from, for the values drawn again or near it: the choices it took
/// and the hints its leaves took, in order.
struct Drawn {
  var choices: [Choice]
  var hints: [UInt64]
}

/// One value a law draws, and what it was drawn from.
struct Lawful<Value> {
  var value: Value
  var drawn: Drawn
}

/// How a law draws each value after the first from a draw of one, `one` (decision 171): after a
/// set flag, 1/4, again from the value before's choices and hints; after a clear one and a set
/// one, 1/3, near it; else on its own.
struct Laws<Value> {
  let one: (Source) -> Value

  /// The first value, `a`, drawn on its own.
  func first(_ source: Source) -> Lawful<Value> {
    let own = source.mark
    let value = one(source)
    return Lawful(value: value, drawn: Drawn(choices: source.drawn(since: own), hints: []))
  }

  /// The value after `before`, drawn one of three ways.
  func next(_ source: Source, after before: Drawn) -> Lawful<Value> {
    if source.flag(againChance) { return replayed(before) }
    if source.flag(nearChance) { return near(source, before) }
    return first(source)
  }

  /// A value near `before`, by a hint: where its bit 61 is clear, `before` again with the hint
  /// after its own, where a leaf takes it; else, or where none does, `before`'s choices with one
  /// moved, its hints kept.
  func near(_ source: Source, _ before: Drawn) -> Lawful<Value> {
    let hint = source.even(hintBound)
    if (hint >> nudgeBit) & 1 == 0 {
      let hinted = Drawn(choices: before.choices, hints: before.hints + [hint])
      let replay = Source.replay(hinted.choices, hints: hinted.hints)
      let value = one(replay)
      if replay.tookEveryHint { return Lawful(value: value, drawn: hinted) }
    }
    return replayed(Drawn(choices: moved(source, before.choices), hints: before.hints))
  }

  /// The value `drawn`'s choices draw, each leaf with a neighbour taking the next of its hints.
  func replayed(_ drawn: Drawn) -> Lawful<Value> {
    Lawful(value: one(.replay(drawn.choices, hints: drawn.hints)), drawn: drawn)
  }
}

/// `choices` with one of them, picked at random, moved up or down by a power of two no wider
/// than its bound, held within its bound and 0: the choice's place, the way, and the power, each
/// a choice of `source`'s. None are drawn where there are no choices to move.
func moved(_ source: Source, _ choices: [Choice]) -> [Choice] {
  guard !choices.isEmpty else { return [] }
  var moving = choices
  let at = Int(source.even(UInt64(choices.count - 1)))
  let up = source.flag(0.5)
  let choice = choices[at]
  let width = min(max(63 - choice.bound.leadingZeroBitCount, 0), Int(widestStep))
  let step = UInt64(1) << source.even(UInt64(width))
  let (sum, over) = choice.value.addingReportingOverflow(step)
  let (difference, under) = choice.value.subtractingReportingOverflow(step)
  moving[at].value = up ? min(over ? .max : sum, choice.bound) : (under ? 0 : difference)
  return moving
}
