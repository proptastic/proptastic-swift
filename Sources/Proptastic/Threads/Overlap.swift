import Foundation

/// Which of a schedule's steps overlapped, so could have taken effect either way round: one that
/// began before another and ended after it, else one that began first and ended while the other
/// ran; `focus` first, the step that stopped fitting first, when there is one.
func overlap<S>(_ linearizer: Linearizer<S>, focus: Int?) -> String {
  let calls = linearizer.calls
  let around = { (outer: Int, inner: Int) in
    calls[outer].start < calls[inner].start && calls[inner].end < calls[outer].end
  }
  let across = { (first: Int, second: Int) in
    calls[first].start < calls[second].start && calls[second].start < calls[first].end
  }
  let pairs =
    (focus.map { focus in calls.indices.map { other in (focus, other) } } ?? [])
    + calls.indices.flatMap { one in calls.indices.map { other in (one, other) } }
  if let pair = firstEither(pairs, around) {
    return sentence(linearizer, pair, "ended after it")
  }
  if let pair = firstEither(pairs, across) {
    return sentence(linearizer, pair, "ended while it ran")
  }
  let none = "no two of the threads' steps overlapped"
  // The threads' invariants are checked only once every step is done, so one broken partway needs
  // nothing else to have differed.
  if linearizer.brokeAnInvariant { return none }
  // They ran in one of the orders tried, so what differed the second time isn't the order.
  return """
    \(none), yet run again in that order they ended otherwise: they use something outside their \
    state, such as what every run shares, a clock, a random number or the thread they run on
    """
}

/// The first of `pairs`, either way round, that `test` holds of.
private func firstEither(_ pairs: [(Int, Int)], _ test: (Int, Int) -> Bool) -> (Int, Int)? {
  for (one, other) in pairs {
    if test(one, other) { return (one, other) }
    if test(other, one) { return (other, one) }
  }
  return nil
}

/// `thread 1's withdraw(1) → true began before thread 2's withdraw(100) and …`.
private func sentence<S>(_ linearizer: Linearizer<S>, _ pair: (Int, Int), _ how: String) -> String {
  let (first, second) = pair
  let calls = linearizer.calls
  let one = numbered(linearizer, first, linearizer.said(first))
  let other = numbered(linearizer, second, linearizer.shown(second))
  return """
    thread \(calls[first].thread + 1)'s \(one) began before thread \(calls[second].thread + 1)'s \
    \(other) and \(how)
    """
}

/// `shown`, then which of its thread's steps the step at `index` is, when the thread took more.
private func numbered<S>(_ linearizer: Linearizer<S>, _ index: Int, _ shown: String) -> String {
  let call = linearizer.calls[index]
  let own = linearizer.calls.filter { other in other.thread == call.thread }.count
  return own == 1 ? shown : "\(shown) (step \(call.number))"
}

/// `sentence` two spaces in: broken before its last `and ended` when it's too wide, or between
/// words where it has none.
func wrapped(_ sentence: String, width: Int) -> [String] {
  if 2 + sentence.unicodeScalars.count <= width { return ["  " + sentence] }
  guard let and = sentence.range(of: " and ended ", options: .backwards) else {
    return folded(sentence, width: width)
  }
  return [
    "  " + sentence[..<and.lowerBound], "  " + sentence[sentence.index(after: and.lowerBound)...],
  ]
}

/// `sentence` in lines of at most `width`, two spaces in; a word wider than that has its own.
private func folded(_ sentence: String, width: Int) -> [String] {
  var lines: [String] = []
  for word in sentence.split(separator: " ") {
    if let line = lines.last, line.unicodeScalars.count + 1 + word.unicodeScalars.count <= width {
      lines[lines.count - 1] = "\(line) \(word)"
    } else {
      lines.append("  \(word)")
    }
  }
  return lines
}
