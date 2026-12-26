import Foundation
import Testing

@testable import Proptastic

/// The report of `property`'s failure under `body`, the redraws `redraws` says.
private func failure<each Value>(
  _ property: Property<repeat each Value>, redraws: String = "20",
  _ body: @escaping (repeat each Value) throws -> Void
) async throws -> String {
  let issues = await reported { reporting in
    await property.seed(0x5eed).tries(1_000).check(
      reporting: reporting, launch: ["PROPTASTIC_REDRAWS": redraws], body)
  }
  return try #require(issues.only)
}

/// The value after `key` in `report`, on its line or, stacked, the next.
private func fact(_ key: String, _ report: String) -> String {
  let lines = report.split(separator: "\n", omittingEmptySubsequences: false)
  guard
    let at = lines.firstIndex(where: { line in line.hasSuffix(key) || line.contains(key + " ") })
  else { return report }
  let after = lines[at].components(separatedBy: key).last ?? ""
  let value = after.isEmpty && at + 1 < lines.count ? String(lines[at + 1]) : after
  return value.trimmingCharacters(in: .whitespaces)
}

/// The counterexample `report` shows.
private func counterexample(_ report: String) -> String {
  fact("counterexample:", report)
}

/// The pin line of `report`.
private func pin(_ report: String) -> String {
  fact("pin it:", report)
}

/// Two 32-bit numbers, named `a` and `b`.
private var ab: Property<Int32, Int32> {
  forAll(integers(Int32.self).named("a"), integers(Int32.self).named("b"))
}

/// Two 32-bit numbers, unnamed.
private var pair: Property<Int32, Int32> { forAll(integers(Int32.self), integers(Int32.self)) }

/// 0 or 1, as a `T`.
private func bit<T: FixedWidthInteger>(_ type: T.Type) -> Integers<T> {
  integers(T.self).atLeast(0).atMost(1)
}

/// A part of a value that didn't matter is left out of the counterexample (decision 192), and a
/// named draw is said by an earlier one it follows (decision 193). The pin line keeps every value.
@Suite struct PartsAndRelationsTests {
  /// A value drawn by its type leaves out a part that didn't matter, as one drawn by hand does.
  @Test func aPartOfAValueDrawnByTypeIsLeftOut() async throws {
    let gift = try await failure(forAll(any([Line].self))) { lines in
      #expect(lines.allSatisfy { line in !line.gift })
    }
    #expect(counterexample(gift) == "[Line(quantity: _, gift: true)]")
    #expect(pin(gift) == ".example([Line(quantity: 0 as UInt8, gift: true)])")
    let many = try await failure(forAll(any(Ticket.self))) { ticket in
      #expect(ticket.lines.allSatisfy { line in line.quantity < 10 })
    }
    #expect(counterexample(many) == "Ticket(lines: [Line(quantity: 10, gift: _)])")
  }

  @Test func anEqualDrawIsSaidByTheEarlier() async throws {
    let said = try await failure(ab) { first, second in #expect(first != second) }
    #expect(counterexample(said) == "a = 0, b = a")
    #expect(pin(said) == ".example(/* a */ 0 as Int32, /* b */ 0 as Int32)")
    let plain = try await failure(ab, redraws: "0") { first, second in #expect(first != second) }
    #expect(counterexample(plain) == "a = 0, b = 0")
    #expect(pin(plain) == pin(said))
  }

  @Test func aDrawOneMoreOneLessOrNegatedIsSaidByTheEarlier() async throws {
    let next = try await failure(ab) { first, second in #expect(second != first &+ 1) }
    #expect(counterexample(next) == "a = 0, b = a + 1")
    let previous = try await failure(ab) { first, second in #expect(second != first &- 1) }
    // Lowering both by twos stops at 1 and 0: the one less can't go below 0 with the other at 1,
    // where the two would have to move apart.
    #expect(counterexample(previous) == "a = 1, b = a - 1")
    let negated = try await failure(ab) { first, second in
      #expect(first == 0 || second != 0 &- first)
    }
    #expect(counterexample(negated) == "a = 1, b = -a")
  }

  /// `a = 1000, b = a` would read as failing for any `a`, which it doesn't.
  @Test func aRelationThatHoldsOnlyForSomeValuesIsNotSaid() async throws {
    let said = try await failure(ab) { first, second in #expect(first != second || first < 1000) }
    #expect(counterexample(said) == "a = 1000, b = 1000")
  }

  @Test func drawsWithoutNamesOrOfOtherTypesAreNotRelated() async throws {
    let unnamed = try await failure(pair) { first, second in #expect(first != second) }
    #expect(counterexample(unnamed) == "0, 0")
    let oneNamed = forAll(integers(Int32.self).named("a"), integers(Int32.self))
    let named = try await failure(oneNamed) { first, second in #expect(first != second) }
    #expect(counterexample(named) == "a = 0, 0")
    let mixed = forAll(integers(Int32.self).named("a"), integers(Int64.self).named("b"))
    let other = try await failure(mixed) { first, second in #expect(Int64(first) != second) }
    #expect(counterexample(other) == "a = 0, b = 0")
  }

  @Test func textIsRelatedOnlyWhenEqual() async throws {
    let texts = forAll(strings().named("a"), strings().named("b"))
    let said = try await failure(texts) { first, second in #expect(first != second) }
    #expect(counterexample(said) == #"a = "", b = a"#)
  }

  @Test func aDrawIsSaidByAnEarlierOnePastADrawThatDidntMatter() async throws {
    let three = forAll(
      integers(Int32.self).named("a"), integers(Int32.self).named("b"),
      integers(Int32.self).named("c"))
    let said = try await failure(three) { first, _, third in #expect(third != first &+ 1) }
    #expect(counterexample(said) == "a = 0, b = 0, c = a + 1")
    #expect(said.contains("fails for any: b\n"))
    let free = try await failure(three) { first, _, _ in #expect(first != 0) }
    #expect(counterexample(free) == "a = 0, b = 0, c = 0")
    #expect(free.contains("fails for any: b, c\n"))
  }

  /// Five waits that must add up to less than 9 ms shrink to `[0, 0, 0, 0, 9]`, and hardly a fresh
  /// five adds up to less, so fresh draws alone said the waits didn't matter. Their simplest
  /// value, five 0s, passes, and is tried first (decision 197): they mattered, and their parts
  /// are checked instead, the last wait the one that does.
  @Test func aDrawThatFailsFromAThresholdUpMattered() async throws {
    let waits = lists(integers(Int32.self).atLeast(0).atMost(100)).ofSize(5).named("waits")
    let property = forAll(waits, integers(Int32.self).atLeast(0).atMost(1_000).named("retries"))
    let said = try await failure(property) { waits, _ in #expect(waits.reduce(0, +) < 9) }
    #expect(counterexample(said) == "waits = [_, _, _, _, 9], retries = 0")
    #expect(fact("fails for any:", said) == "retries")
  }

  /// At most four relations are checked: past them, a draw that follows another is said as it is.
  /// Each check between draws that must be 0 doesn't hold, and draws of other types aren't checked.
  @Test func atMostFourRelationsAreChecked() async throws {
    let (int32, int64, int8) = (bit(Int32.self), bit(Int64.self), bit(Int8.self))
    // y by x, d by a, e by a, then e by d: the fourth holds.
    let fourthHolds = forAll(
      int32.named("a"), int64.named("x"), int64.named("y"), int32.named("d"), int32.named("e"))
    let said = try await failure(fourthHolds) { first, wide, wider, fourth, fifth in
      #expect(first != 0 || wide != 0 || wider != 0 || fifth != fourth)
    }
    #expect(counterexample(said) == "a = 0, x = 0, y = 0, d = 0, e = d")
    // q by p first: e by d is the fifth.
    let fifthUnchecked = forAll(
      int32.named("a"), int64.named("x"), int64.named("y"), int8.named("p"), int8.named("q"),
      int32.named("d"), int32.named("e"))
    let unsaid = try await failure(fifthUnchecked) { one, wide, wider, small, tiny, four, five in
      let zeros = [Int64(one), wide, wider, Int64(small), Int64(tiny)].allSatisfy { $0 == 0 }
      #expect(!zeros || five != four)
    }
    #expect(counterexample(unsaid) == "a = 0, x = 0, y = 0, p = 0, q = 0, d = 0, e = 0")
  }

  @Test func elementsThatDidntMatterAreLeftOut() async throws {
    let bytes = forAll(lists(integers(UInt16.self)))
    let last = { (xs: [UInt16]) in #expect(xs.count < 3 || xs[2] != 0) }
    let said = try await failure(bytes, last)
    #expect(counterexample(said) == "[_, _, 0]")
    #expect(pin(said) == ".example([0 as UInt16, 0 as UInt16, 0 as UInt16])")
    let plain = try await failure(bytes, redraws: "0", last)
    #expect(counterexample(plain) == "[0, 0, 0]")
    let second = try await failure(bytes) { xs in #expect(xs.count < 2 || xs[1] < 10) }
    #expect(counterexample(second) == "[_, 10]")
  }

  /// A draw that didn't matter at all keeps its whole value: `fails for any:` names it.
  @Test func aDrawThatDidntMatterKeepsItsParts() async throws {
    let both = forAll(integers(Int32.self).named("a"), lists(integers(UInt16.self)).named("xs"))
    let said = try await failure(both) { first, _ in #expect(first < 7) }
    #expect(counterexample(said) == "a = 7, xs = []")
    let some = try await failure(both) { first, xs in #expect(first < 7 || xs.count < 2) }
    #expect(counterexample(some) == "a = 7, xs = [_, _]")
    let twoAny = forAll(
      integers(Int32.self).named("a"), lists(integers(UInt16.self)).ofSize(2).named("xs"))
    let kept = try await failure(twoAny) { first, _ in #expect(first < 7) }
    #expect(counterexample(kept) == "a = 7, xs = [0, 0]")
    #expect(kept.contains("fails for any: xs\n"))
  }

  @Test func aTuplesFieldThatDidntMatterIsLeftOut() async throws {
    let pairs = forAll(lists(domain(integers(UInt8.self), integers(UInt8.self)) { ($0, $1) }))
    let said = try await failure(pairs) { xs in #expect(xs.isEmpty || xs[0].1 < 6) }
    #expect(counterexample(said) == "[(_, 6)]")
  }

  @Test func aStructsFieldsThatDidntMatterAreLeftOutAfterTheirLabels() async throws {
    let trades = forAll(
      domain(strings(), booleans(), integers(Int32.self), integers(Int32.self), into: Trade.init))
    let said = try await failure(trades) { trade in
      #expect(!trade.overflows)
    }
    #expect(
      counterexample(said) == "Trade(symbol: _, buy: _, quantity: 2, priceInCents: 0x4000_0000)")
    let pinned =
      #"Trade(symbol: "", buy: false, quantity: 2 as Int32, priceInCents: 0x4000_0000 as Int32)"#
    #expect(pin(said) == ".example(\(pinned))")
  }

  /// Either element may be anything, but not both: one of them has to be 0.
  @Test func partsThatOnlyDontMatterOneAtATimeAreKept() async throws {
    let said = try await failure(forAll(lists(integers(UInt16.self)))) { xs in
      #expect(xs.count != 2 || (xs[0] != 0 && xs[1] != 0))
    }
    #expect(counterexample(said) == "[0, 0]")
  }

  @Test func aSetsElementsAreNotLeftOut() async throws {
    let said = try await failure(forAll(sets(integers(UInt8.self)))) { xs in #expect(xs.count < 2) }
    #expect(counterexample(said) == "Set([0, 1])")
  }

  /// A part shown twice changes two items when drawn afresh, which no one `_` stands for.
  @Test func aPartShownInTwoPlacesIsNotLeftOut() async throws {
    let twice = forAll(lists(integers(UInt8.self)).map { xs in xs + xs })
    let said = try await failure(twice) { xs in #expect(xs.count < 4) }
    #expect(counterexample(said) == "[0x00, 0x00, 0x00, 0x00] as [UInt8]")
  }

  /// A value of 9 or more fails, so 20 fresh values, few of them under 9, would leave it out.
  @Test func aPartIsTriedAtItsSimplestFirst() async throws {
    let one = forAll(lists(integers(Int.self).atLeast(0).atMost(1_000_000)).ofSize(1))
    let said = try await failure(one) { xs in #expect(xs[0] < 9) }
    #expect(counterexample(said) == "[9]")
  }

  /// A draw whose parts are left out says its parts, though another follows it.
  @Test func aDrawWithPartsLeftOutIsNotRelated() async throws {
    let digits = lists(integers(Int.self).atLeast(0).atMost(1)).ofSize(2)
    let both = forAll(digits.named("xs"), digits.named("ys"))
    let said = try await failure(both) { xs, ys in #expect(xs[1] != ys[1]) }
    #expect(counterexample(said) == "xs = [_, 0], ys = [_, 0]")
  }
}

/// A trade, its value the quantity times the price.
private struct Trade {
  let symbol: String
  let buy: Bool
  let quantity: Int32
  let priceInCents: Int32

  /// Whether its value doesn't fit 32 bits.
  var overflows: Bool { quantity.multipliedReportingOverflow(by: priceInCents).overflow }
}
