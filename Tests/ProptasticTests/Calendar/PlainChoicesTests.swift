import Testing

@testable import Proptastic

/// `seconds` and `nanos` into `day`.
private func at(_ day: Day, _ seconds: Int64, _ nanos: Int64 = 0) -> DateTime {
  DateTime(day: day, nanos: seconds * 1_000_000_000 + nanos)
}

/// What `choices` draw from `stamps`, replayed.
private func replaying(_ stamps: Stamps, _ choices: [UInt64]) throws -> DateTime {
  let text = choices.map(String.init).joined(separator: " ")
  return try replayed(domain { source in stamps.draw(source) }, text).value
}

private let march = Day(year: 2026, month: 3, day: 1)

/// The choices that draw a day or a time plainly, which an edge says so it shrinks as the value
/// it is (decision 80).
@Suite struct PlainChoicesTests {
  @Test func eachDrawnDateTimeIsDrawnAgainFromItsPlainChoices() throws {
    let low = at(march, 3_600, 250)
    let high = at(march.plus(2), 7_200, 500)
    let hourly = GridStep(nanos: 3_600 * nanosPerSecond, said: "1h")
    let domains = [
      Stamps.window,
      try Stamps(said: "dateTimes()", low: low, high: high, step: nil),
      try Stamps(said: "dateTimes()", low: low, high: high, step: hourly),
    ]
    for stamps in domains {
      for value in sampled(domain { source in stamps.draw(source) }, seed: 0x5eed, count: 100) {
        let plain = try #require(stamps.plainChoices(of: value), "\(value)")
        #expect(try replaying(stamps, plain) == value, "\(value)")
      }
    }
  }

  @Test func aFractionSaysWhetherItHasOneOnlyWhereItCan() throws {
    let low = at(march, 10, 250)
    let stamps = try Stamps(said: "dateTimes()", low: low, high: at(march, 10, 250), step: nil)
    // The bound's own second, its one nanosecond: no fraction to say.
    #expect(stamps.plainChoices(of: low) == [0, 0, 0])
    let free = try Stamps(said: "dateTimes()", low: low, high: at(march, 11, 500), step: nil)
    #expect(free.plainChoices(of: low) == [0, 0, 0, 0])
    #expect(free.plainChoices(of: at(march, 10, 251)) == [0, 0, 0, 1, 1])
    #expect(free.plainChoices(of: at(march, 11, 500)) == [0, 0, 1, 1, 500])
  }

  @Test func aDayInTwoEdgeClassesIsDrawnAsAnEdgeOfTheFirst() {
    let monthEnd = Day(year: 2026, month: 3, day: 31)
    let earlier = Day(year: 2026, month: 2, day: 28)
    let later = Day(year: 2026, month: 4, day: 30)
    let choices = edgeChoices([[earlier, monthEnd], [monthEnd, later]])
    #expect(choices[monthEnd] == [1, 0, 1])
    #expect(choices[earlier] == [1, 0, 0] && choices[later] == [1, 1, 1])
  }

  @Test func aValueTheDomainDoesntDrawHasNoPlainChoices() throws {
    let low = at(march, 10, 250)
    let free = try Stamps(said: "dateTimes()", low: low, high: at(march, 11, 500), step: nil)
    #expect(free.plainChoices(of: at(march, 10, 249)) == nil)
    #expect(free.plainChoices(of: at(march, 11, 501)) == nil)
    #expect(free.plainChoices(of: at(march, 12)) == nil)
    #expect(free.plainChoices(of: at(march.plus(1), 10, 250)) == nil)
    let hourly = GridStep(nanos: 3_600 * nanosPerSecond, said: "1h")
    let grid = try Stamps(said: "dateTimes()", low: low, high: at(march, 7_200), step: hourly)
    #expect(grid.plainChoices(of: at(march, 3_600)) == [0, 0, 0])
    #expect(grid.plainChoices(of: at(march, 7_200)) == [0, 0, 1])
    #expect(grid.plainChoices(of: at(march, 0)) == nil)
    #expect(grid.plainChoices(of: at(march, 3_601)) == nil)
    #expect(grid.plainChoices(of: at(march, 10_800)) == nil)
  }

  @Test func aDayLeftOutHasNoPlainChoices() throws {
    let weekdays = try Days(
      said: "dates()", low: march, high: march.plus(13), leaving: [{ day in day.weekday >= 5 }])
    // 1 March 2026 is a Sunday: the Monday after it is the first day left.
    #expect(weekdays.plainChoices(of: march) == nil)
    let monday = try #require(weekdays.plainChoices(of: march.plus(1)))
    #expect(
      try replayed(domain { source in weekdays.draw(source) }, "0 \(monday[1])").value
        == march.plus(1))
    #expect(weekdays.bounds == march...march.plus(13))
  }
}
