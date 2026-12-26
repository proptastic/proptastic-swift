import Testing

/// What would have taken a stuck shrink further: the least change to the choices it stopped at, of
/// a few kinds, that still fails and is simpler. It names the gap; the shrinker isn't told.
struct ClosestChange: Equatable {
  /// A kind of change, or that none was found.
  let kind: String
  /// The choices after it.
  let choices: [UInt64]

  static let none = ClosestChange(kind: "none found", choices: [])

  /// The first change to `values` that `fails`, which also asks that it be simpler: from the kinds
  /// that touch the fewest places to those that touch the most.
  static func to(_ values: [UInt64], fails: @escaping ([UInt64]) -> Bool) -> ClosestChange {
    let trying = ChangeSearch(fails)
    let ways: [(kind: String, tries: () -> Bool)] = [
      ("one changed", { trying.changed(values, 1, .near) }),
      ("a run deleted", { trying.deleted(values, trying.works) }),
      ("equals changed together", { trying.equalsChanged(values) }),
      ("two changed", { trying.changed(values, 2, .near) }),
      (
        "a run deleted, one changed",
        { trying.deleted(values) { left in trying.changed(left, 1, .near) } }
      ),
      ("three changed", { trying.changed(values, 3, .few) }),
      (
        "a run deleted, two changed",
        { trying.deleted(values) { left in trying.changed(left, 2, .few) } }
      ),
    ]
    for way in ways where way.tries() {
      if let found = trying.found { return ClosestChange(kind: way.kind, choices: found) }
    }
    return .none
  }
}

/// How many of the lowest values a choice is changed to, and how far to each side of its own.
private struct ChangeReach {
  let lowest: UInt64
  let near: UInt64

  static let near = ChangeReach(lowest: 4, near: 2)
  static let few = ChangeReach(lowest: 2, near: 0)

  /// The values `value` is changed to, lowest first.
  func others(_ value: UInt64) -> [UInt64] {
    let low = value - min(value, near)
    let high = value + min(UInt64.max - value, near)
    return Set(Array(0...lowest) + Array(low...high)).subtracting([value]).sorted()
  }
}

/// The candidates tried so far. Each kind says whether the search is over: one works, or the most
/// have been tried.
private final class ChangeSearch {
  /// The most candidates tried before giving up on a shrink, as a long input has very many.
  private static let most = 60_000

  private let fails: ([UInt64]) -> Bool
  private var tried = 0
  private(set) var found: [UInt64]?

  init(_ fails: @escaping ([UInt64]) -> Bool) {
    self.fails = fails
  }

  func works(_ candidate: [UInt64]) -> Bool {
    if tried == Self.most { return true }
    tried += 1
    if fails(candidate) { found = candidate }
    return found != nil
  }

  /// `values` with each `count` of its places from `from` changed, to each value in `reach`.
  func changed(
    _ values: [UInt64], _ count: Int, _ reach: ChangeReach, from: Int = 0
  ) -> Bool {
    if count == 0 { return works(values) }
    return (from..<max(from, values.count)).contains { at in
      reach.others(values[at]).contains { other in
        var next = values
        next[at] = other
        return changed(next, count - 1, reach, from: at + 1)
      }
    }
  }

  /// `values` with each value that is in several places lowered in all of them.
  func equalsChanged(_ values: [UInt64]) -> Bool {
    Set(values).sorted().contains { value in
      ChangeReach.near.others(value).filter { other in other < value }.contains { other in
        works(values.map { one in one == value ? other : one })
      }
    }
  }

  /// `values` with each run of them deleted, the longest first, each handed to `then`.
  func deleted(_ values: [UInt64], _ then: ([UInt64]) -> Bool) -> Bool {
    (0..<values.count).contains { kept in
      (0...kept).contains { at in
        then(Array(values[..<at] + values[(at + values.count - kept)...]))
      }
    }
  }
}

@Suite struct ClosestChangeTests {
  private func kind(_ values: [UInt64], _ fails: @escaping ([UInt64]) -> Bool) -> String {
    let isSimpler = { (candidate: [UInt64]) in
      candidate.count < values.count
        || candidate.count == values.count && candidate.lexicographicallyPrecedes(values)
    }
    return ClosestChange.to(values) { candidate in isSimpler(candidate) && fails(candidate) }.kind
  }

  @Test func theLeastChangeThatFailsIsNamed() {
    #expect(kind([5, 0]) { values in (values.first ?? 5) < 5 } == "one changed")
    #expect(kind([2, 0]) { values in values == [0, 1] } == "two changed")
    #expect(kind([1, 7, 7, 7]) { values in values == [1, 0, 0, 0] } == "equals changed together")
    #expect(kind([1, 2, 3]) { values in values == [1, 4] } == "a run deleted, one changed")
    #expect(kind([0]) { _ in false } == "none found")
  }
}
