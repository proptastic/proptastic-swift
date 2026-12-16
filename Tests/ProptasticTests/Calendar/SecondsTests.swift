import Foundation
import Testing

@testable import Proptastic

/// The seconds `nanos` nanoseconds are, as Swift reads them from text: the `Double` nearest them.
private func readAsText(_ nanos: Int128) throws -> Double {
  try #require(Double("\(nanos)e-9"))
}

/// Whether `date` is the `Date` its millisecond from 2001 reads as, `Double(k) / 1_000`, as a
/// spreadsheet's serial reads one back.
private func onItsMillisecond(_ date: Date) -> Bool {
  let seconds = date.timeIntervalSinceReferenceDate
  return seconds == (seconds * 1_000).rounded() / 1_000
}

@Suite struct SecondsTests {
  /// The dates page's round trip, failed after 6 tries at seed 0x9c6fdcb8d099da0d: 00:59:21.358
  /// on 31 December 2000 was a day's seconds and the time's added, -82838.64199999999, a `Double`
  /// off the one -82838.642 reads as.
  @Test func aMillisecondIsTheDateItsMillisecondReadsAs() {
    let time = DateTime(day: Day(year: 2000, month: 12, day: 31), nanos: 3_561_358_000_000)
    #expect(time.date.timeIntervalSinceReferenceDate == -82838.642)
    #expect(TimeOfDay(nanos: 3_561_358_000_000).date.timeIntervalSinceReferenceDate == 3_561.358)
  }

  @Test func everyMillisecondDrawsTheDatesItsMillisecondsReadAs() {
    let fromThe1900s = dateTimes().atLeast(Day(year: 1904, month: 1, day: 1).date)
    for seed in UInt64(1)...4 {
      let dates = sampled(fromThe1900s.every(.milliseconds(1)), seed: seed, count: 2_000)
      #expect(dates.first { date in !onItsMillisecond(date) } == nil, "seed \(seed)")
      let clock = sampled(times().every(.milliseconds(1)), seed: seed, count: 500)
      #expect(clock.first { time in !onItsMillisecond(time) } == nil, "seed \(seed)")
    }
  }

  @Test func nanosecondsAreTheNearestSeconds() throws {
    let largest = Int128(Day(year: 999_999_999, month: 12, day: 31).number) * Int128(nanosPerDay)
    let edges: [Int128] = [0, 1, -1, 999_999_999, -1_500_000_000, largest, -largest]
    let drawn = sampled(integers(Int64.self), seed: 0x5eed, count: 2_000).map { nanos in
      Int128(nanos)
    }
    for nanos in edges + drawn + drawn.map({ nanos in nanos * 1_000_003 }) {
      #expect(seconds(nanos: nanos) == (try readAsText(nanos)), "\(nanos)")
    }
  }

  /// Halfway exactly is not past it, either side of zero.
  @Test func halfwayIsNotPast() {
    #expect(!past(1_000_000_000, midway: 0.5, 1.5))
    #expect(past(1_000_000_001, midway: 0.5, 1.5))
    #expect(!past(-1_000_000_000, midway: -1.5, -0.5))
    #expect(past(-999_999_999, midway: -1.5, -0.5))
  }

  /// Either side of 2^33 seconds the `Double`s are spaced 2^-20 below and 2^-19 above, so halfway
  /// between the last below and 2^33 is 2^33 - 2^-21: the lower's last bit counts.
  @Test func halfwayAcrossAPowerOfTwoKeepsTheLowersLastBit() {
    let power = 8_589_934_592.0
    #expect(!past(8_589_934_591_999_999_285, midway: power.nextDown, power))
    #expect(past(8_589_934_591_999_999_700, midway: power.nextDown, power))
    #expect(seconds(nanos: 8_589_934_591_999_999_285) == power.nextDown)
    #expect(seconds(nanos: 8_589_934_591_999_999_700) == power)
  }
}
