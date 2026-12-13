/// Deleting and zeroing: runs of choices, then draws' spans too long to go as a run.
extension Shrinker {
  /// Deletes each run of choices, of each length from the longest to 1.
  func deleteRuns() async -> Bool {
    var progress = false
    for length in (1...longestRun).reversed() {
      progress = await deleteRuns(of: length) || progress
    }
    return progress
  }

  /// Deletes each run of `length` choices, trying the same place again after one goes.
  private func deleteRuns(of length: Int) async -> Bool {
    var progress = false
    var at = 0
    while at + length <= count {
      if await attempt(without(current.choices, at: at, count: length)) {
        progress = true
      } else {
        at += 1
      }
    }
    return progress
  }

  /// Deletes each draw's span longer than the longest run, outermost first: a record of more than
  /// 8 choices goes in one deletion.
  func deleteLongSpans() async -> Bool {
    var progress = false
    var span = 0
    while span < current.spans.count {
      let (from, length) = (current.spans.from(span), current.spans.length(span))
      // The spans are the candidate's once one goes: the one at this place is the next to try.
      if length > longestRun, from + length <= count,
        await attempt(without(current.choices, at: from, count: length))
      {
        progress = true
      } else {
        span += 1
      }
    }
    return progress
  }

  /// Sets each run of choices to 0, of each length from the longest to 1, where any isn't.
  func zeroRuns() async -> Bool {
    var progress = false
    for length in (1...longestRun).reversed() {
      var at = 0
      while at + length <= count {
        progress = await attemptZero(from: at, to: at + length) || progress
        at += 1
      }
    }
    return progress
  }

  /// Sets each draw's span longer than the longest run to 0, outermost first: a value of more than
  /// 8 choices made its simplest at once.
  func zeroLongSpans() async -> Bool {
    var progress = false
    var span = 0
    while span < current.spans.count {
      let from = current.spans.from(span)
      let to = min(current.spans.to(span), count)
      if to - from > longestRun {
        progress = await attemptZero(from: from, to: to) || progress
      }
      span += 1
    }
    return progress
  }

  /// The best with the choices from `from` up to `to` set to 0, unless they all are.
  private func attemptZero(from: Int, to: Int) async -> Bool {
    if current.choices[from..<to].allSatisfy({ choice in choice.value == 0 }) { return false }
    var candidate = current.choices
    for at in from..<to {
      candidate[at] = Choice(value: 0, bound: candidate[at].bound)
    }
    return await attempt(candidate)
  }
}
