/// How many values above a lowered choice the attempts ahead try: a filter draws 100 times before
/// it gives up, so with the lowered one, all of them.
let attemptsAhead = 99

/// A candidate with the attempts ahead of a lowered choice a filter drew: the lowered attempt, from
/// `from` up to `end`, then `copies` more of it, the lowered choice at `at` one higher in each. A
/// filter that rejects the lowered value draws its next attempt from the choices after it, so one
/// run finds the least value at or above it the filter keeps (decision 183).
struct Ahead {
  let choices: [Choice]
  let at: Int
  let from: Int
  let end: Int
  let copies: Int

  /// The lowered value, the first attempt's.
  var lowered: UInt64 { choices[at].value }

  /// How many choices each attempt holds.
  var length: Int { end - from }

  /// Which attempt the filter kept, as `drawn` says: 0 for the lowered one, `n` for the `n`th
  /// ahead, and nil for none of them.
  func kept(_ drawn: Typed) -> Int? {
    let spans = drawn.spans
    guard let attempt = spans.innermost(at, [.attempt]) else { return nil }
    // The lowered attempt's own place is -length, so it's the 0th.
    let place = spans.from(lastAttempt(spans, attempt)) - end
    guard place % length == 0, place / length < copies else { return nil }
    return place / length + 1
  }

  /// Whether `drawn` drew past the `kept`th attempt, reading those after it as its own.
  func readPast(_ drawn: Typed, _ kept: Int) -> Bool {
    drawn.choices.count > end + kept * length
  }
}

extension Ahead {
  /// The best's choices with the one at `at`, which the filter's attempt `attempt`, one of its
  /// spans, holds, lowered to `value`, and that attempt drawn again after it, the choice one higher
  /// each time, up to 99 times and below the best's: none where no value fits between, which is
  /// the lowered choice alone.
  init(_ best: Typed, attempt: Int, at: Int, _ value: UInt64) {
    let from = best.spans.from(attempt)
    let end = min(best.spans.to(attempt), best.choices.count)
    var choices = best.choices
    choices[at].value = value
    let lowered = choices[from..<end]
    let copies = Ahead.copies(value, below: best.choices[at].value)
    var ahead: [Choice] = []
    for copy in 0..<copies {
      var again = Array(lowered)
      again[at - from].value = value + UInt64(copy) + 1
      ahead += again
    }
    choices.insert(contentsOf: ahead, at: end)
    self.init(choices: choices, at: at, from: from, end: end, copies: copies)
  }

  /// How many values above `value` and below `below` the attempts ahead try.
  private static func copies(_ value: UInt64, below: UInt64) -> Int {
    var copies = 0
    while copies < attemptsAhead, value + UInt64(copies) + 1 < below {
      copies += 1
    }
    return copies
  }
}

/// The last attempt the filter that drew `attempt` drew: the one it kept, if any.
private func lastAttempt(_ spans: Spans, _ attempt: Int) -> Int {
  let parent = spans.spans[attempt].parent
  var last = attempt
  for span in (attempt + 1)..<spans.count
  where spans.spans[span].parent == parent && spans.label(span) == .attempt {
    last = span
  }
  return last
}

/// Lowering what a filter drew. A value a filter rejects reads as a pass to the other passes, as
/// the filter draws its next attempt from the choices after the candidate, all 0: so under a filter
/// that keeps few, a binary search stops where the values below are rejected (decision 183).
extension Shrinker {
  /// Lowers each choice a filter's attempt holds by a binary search whose every candidate carries
  /// the attempts ahead.
  func lowerFilteredEach() async -> Bool {
    var progress = false
    var at = 0
    while at < count {
      if let attempt = current.spans.innermost(at, [.attempt]) {
        // The choices up to it stay as they are, so the same attempt holds it in every best.
        progress =
          await halve(value(at)) { mid in await self.tryAhead(attempt: attempt, at: at, mid) }
          || progress
      }
      at += 1
    }
    return progress
  }

  /// Runs the choice at `at`, which `attempt` holds, lowered to `value`, with the filter's attempt
  /// drawn again after it at each value above, up to 99 and below its own. That run finds the
  /// least value at or above it the filter keeps, which is then tried alone in the lowered one's
  /// place, unless the run passed with nothing drawn past the attempt that kept it, which the value
  /// alone would draw the same.
  private func tryAhead(attempt: Int, at: Int, _ value: UInt64) async -> Bool {
    let ahead = Ahead(current, attempt: attempt, at: at, value)
    guard let outcome = await run(ahead.choices) else { return false }
    // Taken, or a pass by a test that doesn't say what it drew.
    guard !outcome.taken, let drawn = outcome.ran.drawn else { return outcome.taken }
    guard let kept = ahead.kept(drawn), outcome.ran.failed || ahead.readPast(drawn, kept) else {
      return false
    }
    return await self.attempt(at: at, ahead.lowered + UInt64(kept))
  }
}
