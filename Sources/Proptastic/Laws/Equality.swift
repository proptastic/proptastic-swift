/// The pairs of a law's three draws, by place: `a` and `b`, `b` and `c`, `a` and `c`.
let lawPairs = [(0, 1), (1, 2), (0, 2)]

/// What `checkEquals()` checks of three values: equality's and hashing's laws, in Java's order,
/// reflexive, transitive, symmetric, then hash (decision 151). `equals` is `==`, either way round
/// as its first value's, and `hashed` a value's hash.
struct EqualityLaws<Value> {
  let equals: (Value, Value) -> Bool
  let hashed: (Value) -> Int

  /// The law `values`, `a`, `b` and `c`, break, and how; nil where they break none.
  func broken(_ values: [Value]) -> String? {
    if let at = values.indices.first(where: { at in !equals(values[at], values[at]) }) {
      return "reflexive: \(lawNames[at]) == \(lawNames[at]) is false"
    }
    if equals(values[0], values[1]) && equals(values[1], values[2]) && !equals(values[0], values[2])
    {
      return "transitive: a == b and b == c, but a == c is false"
    }
    return symmetric(values) ?? hash(values)
  }

  /// `symmetric`: `a == b` exactly when `b == a`, of each pair.
  private func symmetric(_ values: [Value]) -> String? {
    for (one, other) in lawPairs {
      let there = equals(values[one], values[other])
      let back = equals(values[other], values[one])
      if there != back {
        let (this, that) = (lawNames[one], lawNames[other])
        return "symmetric: \(this) == \(that) is \(there), but \(that) == \(this) is \(back)"
      }
    }
    return nil
  }

  /// `hash`: equal values hash the same.
  private func hash(_ values: [Value]) -> String? {
    for (one, other) in lawPairs where equals(values[one], values[other]) {
      let (there, back) = (hashed(values[one]), hashed(values[other]))
      if there != back {
        let (this, that) = (lawNames[one], lawNames[other])
        return "hash: \(this) == \(that), but \(this) hashes to \(there) and \(that) to \(back)"
      }
    }
    return nil
  }
}
