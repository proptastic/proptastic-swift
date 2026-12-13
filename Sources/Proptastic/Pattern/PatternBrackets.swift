/// Bracketed classes, as `Regex` writes them.
extension PatternReader {
  /// The operations on classes, refused, by the character written twice for each.
  static let operations: [Unicode.Scalar: String] = [
    "&": "a class intersection", "-": "a class difference", "~": "a class symmetric difference",
  ]

  /// A class at the top of the expression, its `[` read, refused when it holds no character.
  mutating func topClass(from start: Int) throws(Unreadable) -> PatternNode {
    let set = try bracketed(from: start).sure
    guard !set.ranges.isEmpty else {
      throw refused("a class that holds no character", from: start)
    }
    return .characters(PatternClass(set))
  }

  /// The characters a bracketed class holds, its `[` read: its members, together, or every
  /// character but those after `^`. A POSIX class, `[:alpha:]`, is a Unicode property, refused.
  mutating func bracketed(from start: Int) throws(Unreadable) -> Members {
    try refusePosix(from: start)
    let negated = skip("^")
    var held = try member()
    while !skip("]") {
      held = held.union(try member())
    }
    return negated ? held.inverted : held
  }

  /// Refuses a POSIX class, `[:` up to the first `:]`, its `[` read.
  mutating func refusePosix(from start: Int) throws(Unreadable) {
    guard peek() == ":", let close = scalars[at...].firstIndex(of: "]"), close > at + 1,
      scalars[close - 1] == ":"
    else { return }
    at = close + 1
    throw refused("a Unicode property", from: start)
  }

  /// One member of a class: a class inside it, an escape, a range or a literal. An operation on
  /// classes, `&&`, `--` or `~~`, is refused.
  mutating func member() throws(Unreadable) -> Members {
    let start = at
    if let doubled = peek(), doubled == peek(1), let what = Self.operations[doubled] {
      at += 2
      throw refused(what, from: start)
    }
    let first = next()
    switch first {
    case "[": return try bracketed(from: start)
    case "\\": return try memberEscape(from: start)
    default: return ranged(from: first.value)
    }
  }

  /// An escape in a class, its `\` read: a shorthand, quoted text, a named character, or a
  /// character, which may start a range. A Unicode property is refused.
  mutating func memberEscape(from start: Int) throws(Unreadable) -> Members {
    let letter = next()
    if let set = Shorthands.set(letter) {
      return set
    }
    switch letter {
    case "Q": return Members(ScalarSet(quoted().map { point in point...point }))
    case "p", "P": throw refused("a Unicode property", from: start)
    case "N": return Members(ScalarSet([try named(from: start)].map { point in point...point }))
    default: return ranged(from: points(letter)[0])
    }
  }

  /// `lower`, or the range from it to the character after a `-`, where one follows that isn't
  /// the class's end or another `-`. `Regex` refuses a range whose ends are out of order, so its
  /// ends are taken in order rather than trap.
  mutating func ranged(from lower: UInt32) -> Members {
    guard peek() == "-", let after = peek(1), after != "]", after != "-" else {
      return Members(ScalarSet([lower...lower]))
    }
    at += 1
    let upper = bound()
    return Members(ScalarSet([min(lower, upper)...max(lower, upper)]))
  }

  /// A range's upper end: a character, or an escape of one.
  mutating func bound() -> UInt32 {
    let first = next()
    guard first == "\\" else { return first.value }
    return points(next())[0]
  }
}
