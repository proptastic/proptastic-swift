import Foundation
import Testing

@testable import Proptastic

/// A number the environment gives, where a person asks to measure.
private func given(_ name: String) -> UInt64? {
  ProcessInfo.processInfo.environment[name].flatMap(UInt64.init)
}

/// How many seeds to measure, where a person asks to.
private let measuring = given("PROPTASTIC_CHALLENGE_SEEDS")

private let seeds = measuring ?? 50

private let from = given("PROPTASTIC_CHALLENGE_FROM") ?? 1

/// One seed's failure, shrunk: the value it ended at, its choices before and after, the runs.
private struct Ended {
  let value: String
  let before: Int
  let after: Int
  let runs: Int
}

/// What `body` drew from `source` if it fails, nil if it passes or its draw was rejected.
private func failing<Value>(
  _ source: Source, _ body: (Source) -> Value, _ fails: (Value) -> Bool
) -> Typed? {
  let value = body(source)
  return source.rejected == nil && fails(value) ? source.typed : nil
}

/// The first of 10,000 tries from `seed` that fails, its spans kept, or nil if none does.
private func start<Value>(
  _ seed: UInt64, _ body: (Source) -> Value, _ fails: (Value) -> Bool
) -> Typed? {
  var random = SplitMix64(seed: seed)
  for _ in 0..<10_000 {
    let source = Source.random(random.next())
    if failing(source, body, fails) != nil {
      return failing(.spanned(source.choices.choices), body, fails)
    }
  }
  return nil
}

/// What each seed's failure ended at, shrunk as the runner shrinks one, where `body`
/// draws a try and `fails` says.
private func shrunk<Value>(
  _ body: @escaping (Source) -> Value, failing fails: @escaping (Value) -> Bool
) async -> [Ended] {
  var ends: [Ended] = []
  for seed in from..<from + seeds {
    guard let start = start(seed, body, fails) else { continue }
    let test = ShrinkTest.failing { candidate in failing(.spanned(candidate), body, fails) }
    let result = await shrunkRelated(start, seeing: test)
    ends.append(
      Ended(
        value: "\(body(.replay(result.choices.choices)))", before: start.choices.count,
        after: result.choices.choices.count, runs: Int(result.runs)))
  }
  return ends
}

private func said(_ name: String, _ ends: [Ended]) {
  guard measuring != nil else { return }
  let mean = { (of: (Ended) -> Int) in
    String(format: "%.1f", Double(ends.map(of).reduce(0, +)) / Double(ends.count))
  }
  let ways = Dictionary(grouping: ends, by: \.value).mapValues(\.count)
  let ranked = ways.sorted { one, other in one.value > other.value }.prefix(5)
  print(
    "\(name): \(ends.count) failures, \(ways.count) ways to end, \(mean(\.before)) choices to",
    "\(mean(\.after)), \(mean(\.runs)) runs, \(ends.map(\.runs).max() ?? 0) at most"
      + ranked.map { end in "\n  \(end.value)  \(end.key)" }.joined())
}

/// A number, or two expressions added or divided.
private indirect enum Exp: Equatable, CustomStringConvertible {
  case number(Int32)
  case add(Exp, Exp)
  case divide(Exp, Exp)

  var dividesByALiteral0: Bool {
    switch self {
    case .number: false
    case .add(let left, let right): left.dividesByALiteral0 || right.dividesByALiteral0
    case .divide(let left, let right):
      right == .number(0) || left.dividesByALiteral0 || right.dividesByALiteral0
    }
  }

  /// Its value, nil if it divides by 0.
  var value: Int32? {
    switch self {
    case .number(let number): return number
    case .add(let left, let right):
      guard let left = left.value, let right = right.value else { return nil }
      return left &+ right
    case .divide(let left, let right):
      guard let left = left.value, let right = right.value, right != 0 else { return nil }
      return left.dividedReportingOverflow(by: right).partialValue
    }
  }

  var description: String {
    switch self {
    case .number(let number): "\(number)"
    case .add(let left, let right): "(\(left) + \(right))"
    case .divide(let left, let right): "(\(left) / \(right))"
    }
  }

  static func drawn(_ source: Source, depth: Int) -> Exp {
    let kind = depth == 0 ? 0 : source.draw(integers().atLeast(0).atMost(2))
    if kind == 0 { return .number(source.draw(integers(Int32.self))) }
    let left = drawn(source, depth: depth - 1)
    let right = drawn(source, depth: depth - 1)
    return kind == 1 ? .add(left, right) : .divide(left, right)
  }
}

/// A heap of numbers, each at most those below it.
private indirect enum Heap: CustomStringConvertible {
  case empty
  case node(Int32, Heap, Heap)

  var description: String {
    switch self {
    case .empty: "-"
    case .node(let top, let left, let right): "(\(top) \(left) \(right))"
    }
  }

  static func drawn(_ source: Source, least: Int32, depth: Int) -> Heap {
    if depth == 0 || !source.flag(0.5) { return .empty }
    let top = source.draw(integers(Int32.self).atLeast(least))
    let left = drawn(source, least: top, depth: depth - 1)
    return .node(top, left, drawn(source, least: top, depth: depth - 1))
  }

  static func merged(_ one: Heap, _ other: Heap) -> Heap {
    guard case .node(let top, let left, let right) = one else { return other }
    guard case .node(let otherTop, let otherLeft, let otherRight) = other else { return one }
    if top <= otherTop { return .node(top, merged(right, other), left) }
    return .node(otherTop, merged(otherRight, one), otherLeft)
  }

  /// Every number in the heap, in no order: the right side before the left.
  var numbers: [Int32] {
    switch self {
    case .empty: []
    case .node(let top, let left, let right): [top] + right.numbers + left.numbers
    }
  }

  /// The heap's numbers, wrong: only the top is taken in order.
  var wronglySorted: [Int32] {
    switch self {
    case .empty: []
    case .node(let top, let left, let right): [top] + Heap.merged(left, right).numbers
    }
  }
}

/// Two numbers from 1, each a draw of its own.
private func pair(_ source: Source) -> [Int32] {
  let one = source.draw(integers(Int32.self).atLeast(1), in: .draw)
  return [one, source.draw(integers(Int32.self).atLeast(1), in: .draw)]
}

private func apart(_ pair: [Int32]) -> Int32 { abs(pair[0] - pair[1]) }

/// The public shrinking challenge, github.com/jlink/shrinking-challenge: eleven failures that are
/// hard to shrink, each written here from its description alone, shrunk from many seeds.
/// `PROPTASTIC_CHALLENGE_SEEDS=1000` takes that many seeds, from `PROPTASTIC_CHALLENGE_FROM` on, and
/// prints what each check's failures shrank to and what that cost, as our docs' results are
/// measured. Rust's test of the same checks looks for anything simpler that fails.
@Suite struct ShrinkingChallengeTests {
  /// Holds that every seed's failure ended at `smallest`.
  private func every(_ name: String, _ smallest: String, _ ends: [Ended]) {
    said(name, ends)
    #expect(ends.map(\.value) == Array(repeating: smallest, count: Int(seeds)))
  }

  @Test func bound5() async {
    let shorts = lists(integers(Int16.self))
    let sum = { (list: [Int16]) in list.reduce(0, &+) }
    let ends = await shrunk(
      { source in (0..<5).map { _ in source.draw(shorts, in: .draw) } },
      failing: { all in
        all.allSatisfy { list in sum(list) < 256 } && sum(all.map(sum)) >= 5 * 256
      })
    every("bound5", "[[], [], [], [-1], [-32768]]", ends)
  }

  @Test func calculator() async {
    let ends = await shrunk(
      { source in Exp.drawn(source, depth: 4) },
      failing: { exp in
        !exp.dividesByALiteral0 && exp.value == nil
      })
    every("calculator", "(0 / (0 + 0))", ends)
  }

  @Test func coupling() async {
    let indexes = lists(integers().atLeast(0).atMost(10))
    let ends = await shrunk(
      { source in source.draw(indexes, in: .draw) },
      failing: { list in
        list.allSatisfy { index in index < list.count }
          && list.indices.contains { at in list[at] != at && list[list[at]] == at }
      })
    every("coupling", "[1, 0]", ends)
  }

  @Test func deletion() async {
    let drawn = { (source: Source) in
      let list = source.draw(lists(integers(Int32.self)), in: .draw)
      return (list, source.draw(integers(Int32.self), in: .draw))
    }
    let ends = await shrunk(
      drawn,
      failing: { list, number in
        list.filter { each in each == number }.count > 1
      })
    every("deletion", "([0, 0], 0)", ends)
  }

  @Test func difference() async {
    every(
      "difference 1", "[10, 10]", await shrunk(pair, failing: { $0[0] >= 10 && apart($0) == 0 }))
    every(
      "difference 2", "[10, 6]",
      await shrunk(pair, failing: { $0[0] >= 10 && (1...4).contains(apart($0)) }))
    every("difference 3", "[10, 9]", await shrunk(pair, failing: { $0[0] >= 10 && apart($0) == 1 }))
  }

  /// Not one of the challenge's: a sum past the most, which spent every run before an amount was
  /// moved from one number to the next (decision 212).
  @Test func aSumPastTheMost() async {
    let words = integers(UInt64.self)
    let ends = await shrunk(
      { source in [source.draw(words, in: .draw), source.draw(words, in: .draw)] },
      failing: { pair in
        pair[0].addingReportingOverflow(pair[1]).overflow
      })
    every("overflow", "[1, 18446744073709551615]", ends)
  }

  /// Not one of the challenge's: a number of two choices, whose halving went up from each negative
  /// number it tried, and spent every run stepping down two at a time (decision 215).
  @Test func aBigNumberPastALimit() async {
    let ends = await shrunk(
      { source in source.draw(integers(Int128.self), in: .draw) },
      failing: { number in number >= 1000 })
    every("big number", "1000", ends)
  }

  @Test func distinct() async {
    let numbers = lists(integers(Int32.self))
    let ends = await shrunk(
      { source in source.draw(numbers, in: .draw) },
      failing: { list in
        Set(list).count >= 3
      })
    every("distinct", "[0, 1, -1]", ends)
  }

  @Test func largeUnionList() async {
    let nested = lists(lists(integers(Int32.self)))
    let ends = await shrunk(
      { source in source.draw(nested, in: .draw) },
      failing: { lists in
        Set(lists.joined()).count > 4
      })
    every("large union list", "[[0, 1, -1, 2, -2]]", ends)
  }

  @Test func lengthList() async {
    let sized = integers().atLeast(1).atMost(100).flatMap { length in
      lists(integers().atLeast(0).atMost(1000)).ofSize(length)
    }
    let ends = await shrunk(
      { source in source.draw(sized, in: .draw) },
      failing: { list in
        list.contains { number in number >= 900 }
      })
    every("length list", "[900]", ends)
  }

  @Test func nestedLists() async {
    let nested = lists(lists(integers(Int32.self)))
    let ends = await shrunk(
      { source in source.draw(nested, in: .draw) },
      failing: { lists in
        lists.joined().count > 10
      })
    every("nested lists", "[[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]]", ends)
  }

  @Test func reverse() async {
    let numbers = lists(integers(Int32.self))
    let ends = await shrunk(
      { source in source.draw(numbers, in: .draw) },
      failing: { list in
        Array(list.reversed()) != list
      })
    every("reverse", "[0, 1]", ends)
  }

  @Test func wrongHeap() async {
    let ends = await shrunk(
      { source in Heap.drawn(source, least: 0, depth: 6) },
      failing: { heap in
        heap.wronglySorted != heap.wronglySorted.sorted()
      })
    every("wrong heap", "(0 - (0 (0 - -) (1 - -)))", ends)
  }
}
