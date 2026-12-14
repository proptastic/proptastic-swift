@testable import Proptastic

/// A whole number up to 1,000.
func smalls() -> Integers<UInt32> { integers(UInt32.self).atMost(1000) }

/// A digit.
func digits() -> Integers<UInt32> { integers(UInt32.self).atMost(9) }

/// Lists of `size` digits.
func digitRows(_ size: Int) -> Lists<Integers<UInt32>> { lists(digits()).ofSize(size) }

/// The years 0 to 3,000, the centuries 1900, 2000 and 2100 its edges.
func centuries() -> Edges<Integers<Int32>> {
  integers(Int32.self).atLeast(0).atMost(3_000).edges(1_900, 2_000, 2_100)
}

/// The record of `parts`, each in a field's span, as one value: a tuple.
func tupled<each D: IntoDomain>(_ parts: repeat each D) -> Made<(repeat (each D).Value)> {
  domain(repeat each parts) { (values: repeat (each D).Value) in (repeat each values) }
}

/// A shrink the contract traces: from a start's choices to its summary.
typealias SharedShrink = (String) async throws -> TraceSummary

/// Every scenario of the contract's traces.
func sharedShrinks() -> [String: SharedShrink] {
  let groups = [
    sums(), orders(), records(), draws(), pairs(), flaggedPairs(), sizes(), eights(), rows(),
    others(), texts(),
  ]
  return groups.reduce(into: [:]) { all, some in all.merge(some) { first, _ in first } }
}

/// Sums and counts over a list.
func sums() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["sum"] = { try await from(lists(smalls()), $0) { $0.reduce(0, +) >= 3_500 } }
  shrinks["distinct"] = { try await from(lists(smalls()), $0) { Set($0).count >= 8 } }
  shrinks["falls"] = { start in
    try await from(lists(smalls()), start) { items in
      zip(items, items.dropFirst()).contains { pair in pair.0 > pair.1 + 100 }
    }
  }
  shrinks["first above last"] = { start in
    try await from(lists(smalls()), start) { items in
      items.count >= 4 && items[0] > items[items.count - 1]
    }
  }
  shrinks["echoed"] = { start in
    try await from(lists(digits()), start) { items in
      items.count >= 3 && items[0] == items[2] && items[0] > 3
    }
  }
  shrinks["evens"] = { start in
    try await from(lists(smalls().filter { $0 % 2 == 0 }), start) { $0.reduce(0, +) >= 1_101 }
  }
  return shrinks
}

/// Items whose order matters.
func orders() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["two items or one"] = {
    try await from(lists(smalls()), $0) { $0 == [400, 400] || $0 == [800] }
  }
  shrinks["map"] = {
    try await from(maps(digits(), smalls()), $0) { $0.values.reduce(0, +) >= 1_500 }
  }
  shrinks["in order or not"] = {
    try await from(digitRows(2), $0) { [[2, 1], [1, 2]].contains($0) }
  }
  shrinks["only side by side"] = { start in
    try await from(digitRows(3), start) { [[3, 2, 1], [2, 3, 1], [2, 1, 3]].contains($0) }
  }
  shrinks["uneven rows side by side"] = { start in
    let orders: [[[UInt32]]] = [[[3], [2, 2], [1]], [[2, 2], [3], [1]], [[2, 2], [1], [3]]]
    return try await from(lists(lists(digits()).ofSize(atMost: 6)), start) { orders.contains($0) }
  }
  return shrinks
}

/// The two lists either way round, or the first empty: what the record scenarios fail on.
let eitherWayRound: [([UInt32], [UInt32])] = [([2, 2], [1]), ([1], [2, 2]), ([], [2, 2])]

/// Fields and draws whose order matters.
func records() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["lists in a record in order or not"] = { start in
    try await from(tupled(lists(digits()), lists(digits())), start) { pair in
      eitherWayRound.contains { $0 == pair.0 && $1 == pair.1 }
    }
  }
  shrinks["fields in order or not"] = { start in
    try await from(tupled(digits(), digits()), start) { pair in
      pair == (UInt32(2), UInt32(1)) || pair == (UInt32(1), UInt32(2))
    }
  }
  shrinks["a field and the next one's"] = { start in
    try await from(tupled(digits(), tupled(digits(), digits())), start) { value in
      let (first, (second, third)) = value
      return (first, second, third) == (5, 3, 0) || (first, second, third) == (3, 5, 0)
    }
  }
  return shrinks
}

/// Pairs of values, and values alike.
func pairs() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["two equal"] = { start in
    try await from(tupled(digits(), digits(), digits()), start) {
      $0.0 == $0.1 && $0.0 >= 3 && $0.2 < 5
    }
  }
  shrinks["two that differ"] = { start in
    try await from(tupled(smalls(), smalls(), smalls()), start) {
      $0.0 != $0.1 && $0.1 + $0.2 > 900
    }
  }
  shrinks["pairs"] = { try await from(lists(tupled(digits(), booleans())), $0, hasBoth) }
  shrinks["two or more pairs"] = { start in
    try await from(lists(tupled(digits(), booleans())).ofSize(atLeast: 2), start, hasBoth)
  }
  return shrinks
}

/// Whether `pairs` holds `pair`.
func has(_ pairs: [(UInt32, UInt32)], _ pair: (UInt32, UInt32)) -> Bool {
  pairs.contains { each in each == pair }
}

/// Whether `pairs` holds both `(3, true)` and `(5, false)`.
func hasBoth(_ pairs: [(UInt32, Bool)]) -> Bool {
  pairs.contains { $0 == 3 && $1 } && pairs.contains { $0 == 5 && !$1 }
}

/// Sizes picked, and lists of eight.
func sizes() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["picked size"] = { start in
    try await from(digits().flatMap { digitRows(Int($0)) }, start) { row in
      row.count >= 2 && row.contains { $0 >= 5 }
    }
  }
  shrinks["picked size that may pick no list"] = { start in
    let picked = digits().flatMap { size in
      let fourOn = digitRows(Int(max(size, 4)))
      return domain { source in size < 4 ? [7, 7] : source.draw(fourOn) }
    }
    return try await from(picked, start) { row in row.contains { $0 >= 5 } }
  }
  return shrinks
}

/// Nine threes.
let nineThrees = [UInt32](repeating: 3, count: 9)

/// Rows of digits.
func rows() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["rows"] = { start in
    try await from(lists(lists(digits()).ofSize(atMost: 6)), start) { rows in
      rows.map(\.count).reduce(0, +) >= 10
    }
  }
  shrinks["long rows"] = { start in
    let six = tupled(digits(), digits(), digits(), digits(), digits(), digits())
    let longRows = lists(tupled(six, tupled(smalls(), smalls(), smalls())))
    return try await from(longRows, start) { rows in rows.count >= 2 && rows[1].0.0 > 4 }
  }
  shrinks["nine alike, then one"] = { start in
    try await from(tupled(digitRows(9), digits()), start) { value in
      (value.0 == nineThrees || value.0 == [UInt32](repeating: 0, count: 9)) && value.1 == 1
    }
  }
  shrinks["two long rows or one"] = { start in
    try await from(lists(digitRows(9)), start) { rows in
      (1...2).contains(rows.count) && rows.allSatisfy { $0 == nineThrees }
    }
  }
  return shrinks
}

/// Picks, edges and flags.
func others() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["one of two"] = { start in
    try await from(lists(oneOf(smalls(), smalls().map { $0 + 2_000 })), start) { items in
      items.filter { $0 >= 2_000 }.count >= 2
    }
  }
  shrinks["centuries"] = { start in
    try await from(lists(centuries()), start) { years in
      years.filter { $0 > 0 && $0 % 100 == 0 }.count >= 2
    }
  }
  shrinks["one century"] = { try await from(centuries(), $0) { $0 == 2_000 || $0 == 2_100 } }
  shrinks["three flags"] = { start in
    try await from(lists(booleans()).ofSize(3), start) { $0.filter { $0 }.count >= 2 }
  }
  return shrinks
}

/// A property's two draws whose order matters.
func draws() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["drawn lists in order or not"] = { start in
    try await twoDraws(lists(digits()), start) { first, second in
      eitherWayRound.contains { $0 == first && $1 == second }
    }
  }
  shrinks["draws in order or not"] = { start in
    try await twoDraws(digits(), start) { first, second in
      (first, second) == (2, 1) || (first, second) == (1, 2)
    }
  }
  return shrinks
}

/// Pairs of a flag and a digit, of two digits, and of two longs.
func flaggedPairs() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["two flagged digits"] = { start in
    try await from(lists(tupled(booleans(), digits())).ofSize(2), start) { two in
      two.contains { $0 && $1 == 2 } && two.contains { !$0 && $1 == 5 }
    }
  }
  shrinks["two pairs of digits"] = { start in
    try await from(lists(tupled(digits(), digits())).ofSize(2), start) { two in
      has(two, (1, 9)) && has(two, (0, 3))
    }
  }
  shrinks["longs"] = { start in
    try await from(tupled(integers(Int64.self), integers(Int64.self)), start) { value in
      (value.0 &+ value.1) % 7 == 3 && value.0 > value.1
    }
  }
  return shrinks
}

/// Lists of eight digits.
func eights() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["two eights"] = { start in
    try await from(tupled(digitRows(8), digitRows(8)), start) { value in
      value.0.contains { $0 >= 5 } && value.1.contains { $0 >= 5 }
    }
  }
  shrinks["an eight with two"] = { start in
    try await from(tupled(digitRows(8), digitRows(8)), start) { value in
      value.0[0] >= 5 && value.0[7] >= 5 && value.1.contains { $0 >= 5 }
    }
  }
  shrinks["two digits, then an eight"] = { start in
    try await from(tupled(digits(), digits(), digitRows(8)), start) { value in
      value.1 >= 1 && value.2[0] >= 5 && value.2[7] >= 5
    }
  }
  return shrinks
}

/// Whether two strings differ scalar by scalar, as Rust's do, never by canonical equivalence.
func differ(_ first: String, _ second: String) -> Bool {
  !first.unicodeScalars.elementsEqual(second.unicodeScalars)
}

/// Strings: a length counted in scalars, and two that differ.
func texts() -> [String: SharedShrink] {
  var shrinks: [String: SharedShrink] = [:]
  shrinks["four characters"] = { try await from(strings(), $0) { $0.unicodeScalars.count >= 4 } }
  shrinks["words that differ"] = { start in
    try await from(tupled(strings(), strings()), start) { pair in differ(pair.0, pair.1) }
  }
  shrinks["draws that differ"] = { try await twoDraws(strings(), $0, differ) }
  return shrinks
}
