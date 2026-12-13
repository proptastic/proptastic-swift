import Foundation
import Testing

@testable import Proptastic

/// A time `seconds` after midnight and `nanos` after that.
private func at(_ seconds: UInt64, _ nanos: UInt64 = 0) -> TimeOfDay {
  TimeOfDay(nanos: seconds * nanosPerSecond + nanos)
}

/// The times from `low` to `high` on `step`'s grid, as `times()` builds them.
private func clock(
  _ low: TimeOfDay = at(0), _ high: TimeOfDay = at(86_399, 999_999_999), _ step: GridStep? = nil
)
  throws(Refused) -> Clock
{
  try Clock(said: "times()", low: low, high: high, step: step)
}

/// `clock` as a domain, to replay.
private func drawing(_ clock: Clock) -> Made<TimeOfDay> {
  domain { source in clock.draw(source) }
}

/// What `clock` draws from each golden's choices is its time, `max` the largest choice.
private func draws(_ clock: Clock, _ goldens: [(String, String)]) throws {
  for (choices, wanted) in goldens {
    let text = choices.replacingOccurrences(of: "max", with: "\(UInt64.max)")
    #expect(try replayed(drawing(clock), text).value.description == wanted, "\(choices)")
  }
}

/// The reason the times from `low` to `high` on `step`'s grid are refused.
private func refused(_ low: TimeOfDay, _ high: TimeOfDay, _ step: GridStep? = nil) -> String? {
  do {
    _ = try clock(low, high, step)
    return nil
  } catch {
    return error.reason
  }
}

private let quarterHours = GridStep(nanos: 900 * nanosPerSecond, said: "15m")

@Suite struct ClockTests {
  /// What Java's `TimeDomain` draws from each text's choices, printed by Java's edition: the
  /// second, each as likely as another, then whether there's a fraction, and its nanoseconds.
  @Test func aTimeDrawsFromItsChoicesAsJavasEditionDoes() throws {
    try draws(
      clock(),
      [
        ("", "00:00"), ("1", "00:00:01"), ("2", "00:00:02"), ("0 1 5", "00:00:00.000000005"),
        ("1 1 0", "00:00:01"), ("max", "23:59:59"), ("max 1 max", "23:59:59.999999999"),
        ("5 1 max", "00:00:05.999999999"), ("3600 1 250000000", "01:00:00.250"),
      ])
    try draws(
      clock(at(0), at(86_399, 999_999_999), quarterHours),
      [("", "00:00"), ("1", "00:15"), ("max", "23:45")])
    #expect(try replayed(drawing(clock()), "").choices == "0/86399 0/1")
    #expect(try replayed(drawing(clock(at(0), at(86_399), quarterHours)), "").choices == "0/95")
  }

  @Test func aBoundHoldsTheFractionOnlyOnItsOwnSecond() throws {
    let halfPast = at(9 * 3_600 + 30 * 60 + 15, 500_000_000)
    try draws(
      clock(halfPast),
      [
        ("", "09:30:15.500"), ("0 1 3", "09:30:15.500000003"), ("0 1 max", "09:30:15.999999999"),
        ("1", "09:30:16"), ("max", "23:59:59"),
      ])
    try draws(
      clock(at(0), halfPast), [("", "00:00"), ("max", "09:30:15"), ("max 1 max", "09:30:15.500")])
    try draws(clock(at(600), at(86_399), quarterHours), [("", "00:15"), ("max", "23:45")])
  }

  @Test func aTimeIsWrittenAsISO8601WritesIt() {
    #expect(at(0).description == "00:00")
    #expect(at(3_600 + 120).description == "01:02")
    #expect(at(59).description == "00:00:59")
    #expect(at(0, 250_000_000).description == "00:00:00.250")
    #expect(at(0, 250_000).description == "00:00:00.000250")
    #expect(at(0, 250).description == "00:00:00.000000250")
    #expect(TimeOfDay(nanos: nanosPerDay - 1).description == "23:59:59.999999999")
  }

  @Test func boundsWithNoTimeBetweenOrAStepOffTheDayAreRefused() throws {
    #expect(
      refused(at(2), at(1)) == """
        proptastic: times() has no values, because 00:00:02 is after 00:00:01.
        Swap the bounds, or drop one.
        """)
    #expect(
      refused(at(0), at(86_399), GridStep(nanos: 7 * nanosPerSecond, said: "7s"))
        == "proptastic: times() takes a step that divides a day, so its grid is the same every "
        + "day: 7s doesn't")
    #expect(refused(at(0), at(1), GridStep(nanos: 0, said: "0s"))?.hasSuffix("0s doesn't") == true)
    #expect(
      refused(at(1), at(899), quarterHours)
        == "proptastic: times() has no values: no time between its bounds is a whole 15m from "
        + "midnight")
    #expect(try replayed(drawing(clock(at(900), at(900), quarterHours)), "").value == at(900))
    #expect(try GridStep(nanos: nanosPerDay, said: "1d").dividingADay("t") == nanosPerDay)
  }

  /// A time of one nanosecond's range draws no fraction choice.
  @Test func aSingleTimeDrawsNoFraction() throws {
    let one = try replayed(drawing(clock(at(3, 9), at(3, 9))), "")
    #expect(one.value == at(3, 9) && one.choices == "0/0")
  }

  /// A second before the high bound's takes any fraction; the high bound's own, up to its.
  @Test func aFractionIsHeldOnlyOnTheHighBoundsSecond() throws {
    try draws(
      clock(at(0), at(5, 100)),
      [("0 1 max", "00:00:00.999999999"), ("5 1 max", "00:00:05.000000100")])
  }
}
