import Foundation

/// What `checkOrdering(_:)` checks of three values: a comparison's laws (decision 150), the
/// comparison `compare`, as a `SortComparator` compares, and `equals`, `==`, which it should agree
/// with.
struct OrderLaws<Value> {
  let compare: (Value, Value) -> ComparisonResult
  let equals: (Value, Value) -> Bool

  /// The law `values`, `a`, `b` and `c`, break, and how; nil where they break none: reflexive,
  /// antisymmetric, then transitive.
  func broken(_ values: [Value]) -> String? {
    reflexive(values) ?? antisymmetric(values) ?? transitive(values)
  }

  /// `reflexive`: each value compared with itself is `.orderedSame`.
  private func reflexive(_ values: [Value]) -> String? {
    for at in values.indices {
      let order = compare(values[at], values[at])
      if order != .orderedSame {
        let name = lawNames[at]
        return "reflexive: compare(\(name), \(name)) is \(said(order)), not .orderedSame"
      }
    }
    return nil
  }

  /// `antisymmetric`: two values compared either way give opposite orders.
  private func antisymmetric(_ values: [Value]) -> String? {
    for (one, other) in lawPairs {
      let there = compare(values[one], values[other])
      let back = compare(values[other], values[one])
      if there != reversed(back) {
        let (this, that) = (lawNames[one], lawNames[other])
        return
          "antisymmetric: compare(\(this), \(that)) is \(said(there)) and compare(\(that), \(this)) is "
          + said(back)
      }
    }
    return nil
  }

  /// `transitive`: `a` before `b` before `c` puts `a` before `c`, either way round, and `a`
  /// level with `b` puts them the same way from `c`.
  private func transitive(_ values: [Value]) -> String? {
    let ab = compare(values[0], values[1])
    let bc = compare(values[1], values[2])
    let ac = compare(values[0], values[2])
    if ab == bc && ab != .orderedSame && ac != ab {
      return "transitive: compare(a, b) is \(said(ab)) and compare(b, c) is \(said(bc)), but "
        + "compare(a, c) is \(said(ac))"
    }
    guard ab == .orderedSame, ac != bc else { return nil }
    return "transitive: compare(a, b) is .orderedSame, but compare(a, c) is \(said(ac)) and "
      + "compare(b, c) is \(said(bc))"
  }

  /// The first pair the comparison calls `.orderedSame` that `==` tells apart, or the reverse,
  /// and what a collection kept sorted and unique by the comparison does with them: `consistent
  /// with equals`, which only warns. `shown` writes a value as a failure shows it.
  func warned(_ values: [Value], shown: (Value) -> String) -> String? {
    for (one, other) in lawPairs {
      let level = compare(values[one], values[other]) == .orderedSame
      let equal = equals(values[one], values[other])
      guard level != equal else { continue }
      let (this, that) = (lawNames[one], lawNames[other])
      let (compared, kept) =
        level
        ? ("is .orderedSame", "keeps only one of them")
        : ("isn't .orderedSame", "keeps both as different")
      return
        "! consistent with equals: compare(\(this), \(that)) \(compared), but \(this) == \(that) is "
        + "\(equal), with \(this) = \(shown(values[one])) and \(that) = \(shown(values[other])): a "
        + "collection kept sorted and unique by it \(kept)"
    }
    return nil
  }
}

/// `order` the other way round.
func reversed(_ order: ComparisonResult) -> ComparisonResult {
  switch order {
  case .orderedAscending: .orderedDescending
  case .orderedSame: .orderedSame
  case .orderedDescending: .orderedAscending
  }
}

/// `order` as Swift writes the case: `.orderedAscending`.
func said(_ order: ComparisonResult) -> String {
  switch order {
  case .orderedAscending: ".orderedAscending"
  case .orderedSame: ".orderedSame"
  case .orderedDescending: ".orderedDescending"
  }
}
