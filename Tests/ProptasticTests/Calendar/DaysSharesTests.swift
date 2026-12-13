import Testing

@testable import Proptastic

/// A share the catalogue measures: whether a day is one of its, and Java's figure.
private typealias Measure = (holds: (Day) -> Bool, java: Double)

/// Each of `drawn` counted under the first of `measures` it holds for, as a share of them, held
/// to Java's within a point.
private func held(_ drawn: [Day], _ measures: [Measure]) {
  var counts = Array(repeating: 0, count: measures.count)
  for day in drawn {
    if let first = measures.firstIndex(where: { measure in measure.holds(day) }) {
      counts[first] += 1
    }
  }
  for (count, measure) in zip(counts, measures) {
    let measured = 100 * Double(count) / Double(drawn.count)
    #expect(abs(measured - measure.java) < 1, "\(measured) against \(measure.java)")
  }
}

/// Whether `day` is from 28 December to 4 January.
private func onTheSeam(_ day: Day) -> Bool {
  let civil = day.civil
  return (civil.month == 12 && civil.day >= 28) || (civil.month == 1 && civil.day <= 4)
}

/// Whether `day` is its month's first or last weekday.
private func firstOrLastWeekday(_ day: Day) -> Bool {
  let civil = day.civil
  let isWeekday = { (dayOfMonth: Int64) in
    Day(year: civil.year, month: civil.month, day: dayOfMonth).weekday < 5
  }
  let before = (1..<civil.day).contains(where: isWeekday)
  let after = stride(from: civil.day + 1, through: monthLength(civil.year, civil.month), by: 1)
    .contains(where: isWeekday)
  return !before || !after
}

/// `days`, 40,000 draws from 0x5eed.
private func sampledDays(_ leaving: [Leave]) throws -> [Day] {
  let days = try Days(said: "dates()", low: nil, high: nil, leaving: leaving)
  return sampled(domain { source in days.draw(source) }, seed: 0x5eed, count: 40_000)
}

@Suite struct DaysSharesTests {
  /// The domains catalogue's shares, as Java's edition measures them over 40,000 draws from
  /// `0x5eed`, each a day the shares before it didn't take. Swift's are held to them within a
  /// point, the noise of 40,000 draws being under a quarter of one.
  @Test func theWindowsSharesAreTheCatalogues() throws {
    held(
      try sampledDays([]),
      [
        ({ day in day == anchorDay }, 0.0),
        ({ day in day == earliestDay || day == latestDay }, 2.8),
        (\.isLeapDay, 1.0),
        (onTheSeam, 10.0),
        ({ day in day.civil.day >= 29 }, 10.3),
        ({ _ in true }, 75.9),
      ])
  }

  @Test func weekdaysSharesAreTheCatalogues() throws {
    held(
      try sampledDays([{ day in day.weekday >= 5 }]),
      [
        ({ day in day.weekday >= 5 }, 0.0),
        (firstOrLastWeekday, 20.2),
        ({ day in day.weekday == 0 }, 15.9),
        ({ day in day.weekday == 4 }, 15.4),
        ({ _ in true }, 48.5),
      ])
  }
}
