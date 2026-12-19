import Foundation
import Testing

@testable import Proptastic

/// A row of one value of each size in `sizes`.
private func row(_ sizes: [Int]) -> [Int: Int] {
  sizes.reduce(into: [:]) { row, size in row[size, default: 0] += 1 }
}

/// A sized value in the draw at `draw`.
private func drawn(_ draw: Int, itself: Bool, _ kind: SizedKind, _ size: Int) -> SizedValue {
  SizedValue(draw: draw, itself: itself, kind: kind, size: size)
}

@Suite struct SizeTableTests {
  @Test func aPercentileIsTheLeastSizeWithThatShareAtOrBelow() {
    let oneToTen = row(Array(1...10))
    #expect(percentile(50, of: oneToTen) == 5)
    #expect(percentile(90, of: oneToTen) == 9)
    #expect(percentile(99, of: oneToTen) == 10)
    #expect(percentile(99, of: row([0, 0, 0])) == 0)
    #expect(percentile(1, of: row([7])) == 7)
    #expect(percentile(50, of: row([2, 4])) == 2)
    #expect(percentile(51, of: row([2, 4])) == 4)
    #expect(percentile(50, of: [:]) == 0)
  }

  @Test func eachSizedDrawAndTheSizedValuesInsideItHaveARow() {
    let sizes = Sizes()
    #expect(sizes.isEmpty)
    sizes.add(
      [
        drawn(1, itself: true, .string, 1), drawn(0, itself: false, .string, 4),
        drawn(0, itself: false, .string, 6), drawn(0, itself: true, .list, 2),
      ], names: [nil, nil])
    sizes.add([drawn(0, itself: false, .set, 3)], names: [nil, nil])
    #expect(!sizes.isEmpty)
    let rows = sizes.rows
    #expect(
      rows.map(\.label) == [
        "value 1 of 2", "strings in value 1 of 2", "sets in value 1 of 2", "value 2 of 2",
      ])
    #expect(rows[0].percentiles == Percentiles(p50: 2, p90: 2, p99: 2))
    #expect(rows[1].percentiles == Percentiles(p50: 4, p90: 6, p99: 6))
  }

  @Test func oneDrawIsTheValueAndANamedOneIsItsName() {
    let sizes = Sizes()
    sizes.add(
      [
        drawn(0, itself: true, .map, 1), drawn(0, itself: false, .list, 0),
        drawn(0, itself: false, .map, 2), drawn(0, itself: false, .bytes, 2),
      ], names: [nil])
    #expect(
      sizes.rows.map(\.label) == [
        "the value", "lists in the value", "maps in the value", "byte strings in the value",
      ])
    sizes.add([drawn(1, itself: true, .list, 1)], names: [nil, "basket"])
    #expect(sizes.rows.map(\.label).last == "basket")
  }

  @Test func theTableLinesUpUnderTheClassifyOne() {
    let sizes = Sizes()
    let strings = (0..<100).map { size in drawn(0, itself: false, .string, size) }
    sizes.add(strings + [drawn(0, itself: true, .list, 1_500)], names: [nil])
    #expect(
      sizes.table == """
          sizes                     p50   p90   p99
          the value               1,500 1,500 1,500
          strings in the value       49    89    98
        """)
    let short = Sizes()
    short.add([drawn(0, itself: true, .list, 3)], names: [nil, nil])
    #expect(
      short.table == "  sizes             p50   p90   p99\n  value 1 of 2        3     3     3")
  }

  @Test func anEventRecordsEachRowAndNoneWithoutSizes() {
    #expect(Sizes().recorded == nil)
    let sizes = Sizes()
    sizes.add([drawn(0, itself: true, .list, 4)], names: [nil])
    #expect(sizes.recorded?.text == #"{"the value":{"p50":4,"p90":4,"p99":4}}"#)
  }

  @Test func aDrawMeasuresItsSizedValuesAndWhereEachIs() {
    let source = Source.random(0x5eed)
    _ = Apart([source]).next().draw(lists(strings()).ofSize(2))
    let drawn = source.measured.drawn
    #expect(drawn.count == 3)
    #expect(drawn.map(\.kind) == [.string, .string, .list])
    #expect(drawn.map(\.itself) == [false, false, true])
    #expect(drawn.last?.size == 2)
    let pair = Source.random(1)
    let apart = Apart([pair])
    _ = apart.next().draw(bytes().ofSize(3))
    _ = apart.next().draw(maps(integers(Int8.self), sets(booleans())).ofSize(1))
    let kinds = pair.measured.drawn.map { "\($0.draw) \($0.kind) \($0.itself) \($0.size)" }
    #expect(
      kinds == ["0 bytes true 3", "1 set false \(pair.measured.drawn[1].size)", "1 map true 1"])
  }

  @Test func aStringIsMeasuredInUnicodeScalars() {
    let source = Source.replay([Choice]())
    _ = Apart([source]).next().draw(strings().ofLength(4))
    #expect(source.measured.drawn == [drawn(0, itself: true, .string, 4)])
  }

  @Test func aFailureShowsTheSizesUnderTheClassifyTable() async throws {
    let baskets = lists(strings().ofLength(atMost: 3)).named("basket")
    let said = await told(forAll(baskets).seed(0x5eed)) { basket in
      classify(basket.isEmpty, "empty")
      #expect(basket.count < 4)
    }
    let report = try #require(said.issues.only)
    #expect(
      report.hasSuffix(
        """
          classify    tries
          empty           0    0.0%

          sizes                  p50   p90   p99
          basket                   5     5     5
          strings in basket        3     3     3
        """))
  }

  @Test func aFailureWithNoLabelsShowsNoSizes() async throws {
    let said = await told(forAll(lists(booleans())).seed(0x5eed)) { list in #expect(list.count < 4)
    }
    #expect(
      try #require(said.issues.only).hasSuffix("pin it: .example([false, false, false, false])"))
  }

  @Test func withStatisticsOnAPassShowsItsSizesThoughItHasNoLabels() async {
    let on: Launch = ["PROPTASTIC_STATISTICS": "on"]
    let said = await told(forAll(lists(booleans()), strings()).seed(0x5eed), launch: on) { _, _ in }
    #expect(said.issues.isEmpty)
    #expect(
      said.lines == [
        """
        withStatisticsOnAPassShowsItsSizesThoughItHasNoLabels() passed 100 tries
          sizes             p50   p90   p99
          value 1 of 2        4    16    32
          value 2 of 2        4    13    44
        """
      ])
  }

  @Test func aPassesEventRecordsItsSizes() async throws {
    let package = try Package()
    _ = await reported { reporting in
      await forAll(lists(booleans()).ofSize(20)).seed(0x5eed).check(
        reporting: reporting, keeping: package.origin
      ) { _ in }
    }
    let sizes = try package.event()["sizes"] as? [String: [String: Int]]
    #expect(sizes == ["the value": ["p50": 20, "p90": 20, "p99": 20]])
  }

  @Test func twoSizedValuesSideBySideAreEachTheDrawItself() {
    let source = Source.random(1)
    let joined = domain(lists(booleans()).ofSize(1), lists(booleans()).ofSize(2)) { one, two in
      one + two
    }
    _ = Apart([source]).next().draw(joined)
    #expect(source.measured.drawn.map(\.itself) == [true, true])
  }

  @Test func aDrawPastTheNamesIsNamedAsOneOfThem() {
    let sizes = Sizes()
    sizes.add([drawn(0, itself: true, .list, 1)], names: [])
    #expect(sizes.rows.map(\.label) == ["the value"])
    sizes.add([drawn(1, itself: true, .list, 1)], names: [nil])
    #expect(sizes.rows.map(\.label) == ["the value", "the value"])
  }

  @Test func aDiscardedTrysSizesArentCounted() async {
    let on: Launch = ["PROPTASTIC_STATISTICS": "on"]
    // Half the tries draw three items and are discarded, so the health checks let the run pass.
    let twoOrThree = elements(2, 3).flatMap { count in lists(booleans()).ofSize(count) }
    let said = await told(forAll(twoOrThree).seed(0x5eed).tries(30), launch: on) { list in
      try assume(list.count == 2)
    }
    #expect(
      said.lines.last?.hasSuffix("\n  the value        2     2     2") == true, "\(said.lines)")
  }
}
