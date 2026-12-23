/// Every number made its rank among those of its bound, all in one step (decision 203): numbers
/// that only have to stay in order, such as the keys of a tree, go down a notch at a time when each
/// is lowered alone, as the next one is in the way.
extension Shrinker {
  /// The odd and the even numbers ranked apart, which keeps each whole number's sign and their
  /// order, as choices step between the signs; else ranked together.
  func renumber() async {
    for parities: UInt64 in [2, 1] {
      let ranked = ranked(current.choices, parities: parities)
      if ranked != current.choices, await attempt(ranked) { return }
    }
  }
}

/// Numbers ranked together: those of one bound, and of one parity where the two are apart.
private struct RankedAlike: Hashable {
  let bound: UInt64
  let parity: UInt64
}

/// `choices` with each made its rank among those of its kind: 0 stays 0, and a flag as it is.
func ranked(_ choices: [Choice], parities: UInt64) -> [Choice] {
  let alike = Dictionary(grouping: choices.indices) { at in
    RankedAlike(bound: choices[at].bound, parity: choices[at].value % parities)
  }
  var ranked = choices
  for (kind, places) in alike {
    let byValue = Dictionary(grouping: places) { at in choices[at].value }
    // 0 is the lowest even number, whether or not it's there.
    let values = Set(byValue.keys).union(kind.parity == 0 ? [0] : [])
    for (rank, value) in values.sorted().enumerated() {
      for at in byValue[value, default: []] {
        ranked[at] = Choice(value: UInt64(rank) * parities + kind.parity, bound: kind.bound)
      }
    }
  }
  return ranked
}
