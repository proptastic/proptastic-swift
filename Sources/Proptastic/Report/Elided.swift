/// A value as a failure shows it, compared with another and with parts left out (decision 192):
/// where a part drawn afresh showed up, and the value with the parts that didn't matter as `_`,
/// as a pattern leaves them out, `[_, _, 0]`, `(_, 6)`, `Trade(symbol: _, quantity: 2)`.
extension Spelled {
  /// Where `other` differs from this: the way, item by item, to the innermost part that holds
  /// every difference, empty when it's the whole; nil when they're the same. An item is a
  /// bracketed item, or a field's value, its only item.
  func differs(_ other: Spelled) -> [Int]? {
    let children: [(Spelled, Spelled)]
    switch (self, other) {
    case (.text(let one), .text(let two)): return one == two ? nil : []
    case (.field(let prefix, let value), .field(let otherPrefix, let otherValue)):
      guard prefix == otherPrefix else { return [] }
      children = [(value, otherValue)]
    case (.items(let open, let items, let close), .items(let otherOpen, let others, let otherClose))
    where open == otherOpen && close == otherClose && items.count == others.count:
      children = Array(zip(items, others))
    default: return []
    }
    let differing = children.enumerated().compactMap { place, pair in
      pair.0.differs(pair.1).map { inner in [place] + inner }
    }
    guard let first = differing.first else { return nil }
    return differing.count == 1 ? first : []
  }

  /// The part `way` leads to, item by item, as `differs` says a way.
  func part(_ way: ArraySlice<Int>) -> Spelled? {
    guard let first = way.first else { return self }
    switch self {
    case .items(_, let items, _) where first < items.count:
      return items[first].part(way.dropFirst())
    case .field(_, let value) where first == 0: return value.part(way.dropFirst())
    default: return nil
    }
  }

  /// The part at `way` as an item that can be left out: an item in brackets, as it is, or the
  /// field a field's value is in; nil for the whole, a set's element or a dictionary's entry, whose
  /// order isn't theirs alone, or anything else.
  func elidable(_ way: [Int]) -> [Int]? {
    guard part(ArraySlice(way)) != nil, let last = way.last else { return nil }
    let outer = Array(way.dropLast())
    switch part(ArraySlice(outer)) {
    case .items(let open, let items, _): return leavesOut(items[last], from: open) ? way : nil
    case .field:
      guard let field = outer.last, case .items(let open, let items, _) = part(outer.dropLast())
      else { return nil }
      return leavesOut(items[field], from: open) ? outer : nil
    default: return nil
    }
  }

  /// Whether `item`, in brackets that open with `open`, can be left out: not a set's element nor a
  /// dictionary's entry.
  private func leavesOut(_ item: Spelled, from open: String) -> Bool {
    guard open != "Set([" else { return false }
    if case .field = item { return open != "[" }
    return true
  }

  /// This with the parts at `ways` left out, as a pattern leaves them out: an item as `_`, and a
  /// field as `_` after its label, `Trade(symbol: _, quantity: 2)` (decision 192).
  func elided(_ ways: [[Int]]) -> Spelled {
    guard !ways.isEmpty else { return self }
    // The ways into the item at `place`, from it: empty for the item itself.
    let inside = { (place: Int) in
      ways.filter { way in way.first == place }.map { way in Array(way.dropFirst()) }
    }
    switch self {
    case .items(let open, let items, let close):
      let kept = items.enumerated().map { place, item in
        let ways = inside(place)
        return ways.contains([]) ? item.leftOut : item.elided(ways)
      }
      return .items(open: open, items: kept, close: close)
    case .field(let prefix, let value):
      return .field(prefix: prefix, value: value.elided(inside(0)))
    case .text: return self
    }
  }

  /// This item left out: `_`, after its label where it's a field.
  private var leftOut: Spelled {
    guard case .field(let prefix, _) = self else { return .text("_") }
    return .field(prefix: prefix, value: .text("_"))
  }
}
