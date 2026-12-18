import Foundation
import Testing

@testable import Proptastic

/// The Gregorian calendar in UTC.
private let utc: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
  return calendar
}()

/// The counterexamples a property shrank to from each of seeds 1 to `last` it failed from, and how
/// many seeds shrank to each.
private func shrunkFrom<Value>(
  seeds last: UInt64, _ property: Property<Value>, _ body: @escaping (Value) throws -> Void
) async -> [String: Int] {
  var shrunk: [String: Int] = [:]
  var seed: UInt64 = 1
  while seed <= last {
    let issues = await reported { reporting in
      await property.seed(seed).check(reporting: reporting, body)
    }
    if let found = counterexample(in: issues) { shrunk[found, default: 0] += 1 }
    seed += 1
  }
  return shrunk
}

/// The shrunk counterexample a run's issues print, nil if it passed.
private func counterexample(in issues: [String]) -> String? {
  let marker = "shrunk counterexample: "
  let lines = issues.flatMap { issue in issue.split(separator: "\n") }
  guard let line = lines.first(where: { line in line.contains(marker) }) else { return nil }
  return String(line.suffix(from: line.range(of: marker)?.upperBound ?? line.startIndex))
}

/// Whether `year` is a leap year in the Gregorian calendar.
private func isLeap(_ year: Int) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

/// A sparse failure, one only a few inputs cause, shrinks to the nearest one: a binary search stops
/// at a failing value whose neighbour below passes, and the sparse probes cross that gap.
@Suite struct SparseReachTests {
  @Test func aMonthOnAndBackShrinksToTheNearestMonthEnd() async {
    let shrunk = await shrunkFrom(seeds: 100, forAll(dates())) { day in
      let on = utc.date(byAdding: .month, value: 1, to: day) ?? day
      if utc.date(byAdding: .month, value: -1, to: on) != day { throw Broke() }
    }
    #expect(Array(shrunk.keys) == ["2001-01-29T00:00:00Z"])
    #expect(shrunk.values.reduce(0, +) > 90)
  }

  @Test func aYearFailingEvery400thShrinksTo400() async {
    let years = forAll(integers().atLeast(1).atMost(3000)).tries(10_000)
    let shrunk = await shrunkFrom(seeds: 100, years) { year in
      if isLeap(year) != (year % 4 == 0 && year % 100 != 0) { throw Broke() }
    }
    #expect(Array(shrunk.keys) == ["400"])
    #expect(shrunk.values.reduce(0, +) > 90)
  }
}

@Suite struct SparsePassTests {
  @Test func eachChoiceIsDividedBy8DownTo3UntilOneFails() async {
    let start = bare(under(1000, [800, 7]))
    let candidates = await ran(start, failing: [[200, 7]]) { await $0.divideEach() }
    // 7 divided by 8 is 0, left out; by 7 down to 4 it's 1, run once
    let divided: [[UInt64]] = [[100, 7], [114, 7], [133, 7], [160, 7], [200, 7], [200, 1]]
    #expect(candidates == divided + [[200, 2]])
  }

  @Test func aProbeThatKeepsOneChoiceMadeProgressThoughTheNextKeepsNone() async {
    let start = bare(under(1000, [800, 7]))
    #expect(await madeProgress(start, failing: [[200, 7]]) { await $0.divideEach() })
    #expect(await madeProgress(start, failing: [[3, 7]]) { await $0.scanEachUp() })
    #expect(!(await madeProgress(start, failing: []) { await $0.divideEach() }))
    #expect(!(await madeProgress(start, failing: []) { await $0.scanEachUp() }))
  }

  /// A choice the division probe lowers is progress, so the shrink goes round again: there the
  /// next choice is lowered to 0, which no rarer pass tries: a first choice failing every 400th,
  /// the second 100, or 0 where the first is under 1,000.
  @Test func aChoiceDividedDownLetsTheNextRoundLowerAnother() async {
    let fails = { (values: [UInt64]) in
      guard values.count == 2, values[0] > 0, values[0] % 400 == 0 else { return false }
      return values[1] == 100 || (values[0] < 1_000 && values[1] == 0)
    }
    let shrunk = await shrunkBare(bare(under(10_000, [2_800, 100])), fails)
    #expect(shrunk.choices.choices.map(\.value) == [400, 0])
  }

  @Test func aChoiceBelowThreeIsNeverDividedToNothing() async {
    #expect(await ran(bare(under(9, [2, 0]))) { await $0.divideEach() }.isEmpty)
    #expect(!(await madeProgress(bare(under(9, [2])), failing: []) { await $0.divideEach() }))
  }

  @Test func eachChoiceIsTriedFromOneUpBelowItUntilOneFails() async {
    let start = bare(under(1000, [100, 4]))
    let candidates = await ran(start, failing: [[3, 4]]) { await $0.scanEachUp() }
    #expect(candidates == [[1, 4], [2, 4], [3, 4], [3, 1], [3, 2], [3, 3]])
  }

  @Test func theScanStopsAt63() async {
    let candidates = await ran(bare(under(1000, [1000]))) { await $0.scanEachUp() }
    #expect(candidates == (1...63).map { lower in [UInt64(lower)] })
  }
}
