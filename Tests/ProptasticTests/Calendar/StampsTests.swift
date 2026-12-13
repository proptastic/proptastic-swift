import Foundation
import Testing

@testable import Proptastic

/// `seconds` and `nanos` into `day`.
private func at(_ day: Day, _ seconds: Int64, _ nanos: Int64 = 0) -> DateTime {
  DateTime(day: day, nanos: seconds * 1_000_000_000 + nanos)
}

/// The date-times from `low` to `high` on `step`'s grid, as `dateTimes()` builds them.
private func stamps(_ low: DateTime? = nil, _ high: DateTime? = nil, _ step: GridStep? = nil)
  throws(Refused) -> Stamps
{
  try Stamps(said: "dateTimes()", low: low, high: high, step: step)
}

/// What `stamps` draws from each golden's choices is its date-time, `max` the largest choice.
private func draws(_ stamps: Stamps, _ goldens: [(String, String)]) throws {
  for (choices, wanted) in goldens {
    let text = choices.replacingOccurrences(of: "max", with: "\(UInt64.max)")
    let drawn = try replayed(domain { source in stamps.draw(source) }, text).value
    #expect(drawn.description == wanted, "\(choices)")
  }
}

/// The reason the date-times from `low` to `high` on `step`'s grid are refused.
private func refused(_ low: DateTime?, _ high: DateTime?, _ step: GridStep? = nil) -> String? {
  do {
    _ = try stamps(low, high, step)
    return nil
  } catch {
    return error.reason
  }
}

private let hourly = GridStep(nanos: 3_600 * nanosPerSecond, said: "1h")

private let march = Day(year: 2026, month: 3, day: 1)

@Suite struct StampsTests {
  /// What Java's `DateTimeDomain` draws from each text's choices, printed by Java's edition: the
  /// day's choices, then the time's on it.
  @Test func aDateTimeDrawsFromItsChoicesAsJavasEditionDoes() throws {
    try draws(
      stamps(),
      [
        ("", "2001-01-01T00:00"), ("0 1 3600", "2001-01-02T01:00"),
        ("0 2 7 1 9", "2000-12-31T00:00:07.000000009"), ("1 1 0 5", "2000-02-29T00:00:05"),
        ("0 0 max", "2001-01-01T23:59:59"),
      ])
    try draws(
      stamps(at(march, 10 * 3_600, 500_000_000), at(march.plus(1), 9 * 3_600)),
      [
        ("", "2026-03-01T10:00:00.500"), ("0 0 max", "2026-03-01T23:59:59"),
        ("0 0 1", "2026-03-01T10:00:01"), ("0 0 0 1 7", "2026-03-01T10:00:00.500000007"),
        ("0 1 0", "2026-03-02T00:00"), ("0 1 max", "2026-03-02T09:00"),
        ("0 1 max 1 max", "2026-03-02T09:00"),
      ])
    try draws(
      stamps(at(march, 10 * 3_600 + 1_800), nil, hourly),
      [("", "2026-03-01T11:00"), ("0 0 1", "2026-03-01T12:00"), ("0 1 0", "2026-03-02T00:00")])
  }

  @Test func aLowBoundOffTheGridMovesToItsNextPointOrTheNextMidnight() throws {
    try draws(stamps(at(march, 23 * 3_600 + 1), nil, hourly), [("", "2026-03-02T00:00")])
    try draws(stamps(at(march, 3_600), nil, hourly), [("", "2026-03-01T01:00")])
    #expect(try stamps(at(march, 23 * 3_600 + 1), nil, hourly).days.days.first == march.plus(1))
  }

  @Test func aLowBoundAfterTheHighIsRefused() throws {
    #expect(
      refused(at(march, 61), at(march, 60)) == """
        proptastic: dateTimes() has no values, because 2026-03-01T00:01:01 is after \
        2026-03-01T00:01.
        Swap the bounds, or drop one.
        """)
    try draws(stamps(at(march, 60), at(march, 60)), [("", "2026-03-01T00:01")])
    #expect(
      refused(nil, nil, GridStep(nanos: 7, said: "7ns"))?.hasSuffix("every day: 7ns doesn't")
        == true)
    #expect(
      refused(at(march, 1), at(march, 2), hourly)?.hasSuffix(
        "is after 2026-03-01T00:00:02.\nSwap the bounds, or drop one.") == true)
  }

  @Test func aDateTimeIsItsDateInUTCAndBack() {
    #expect(at(anchorDay, 0).date == Date(timeIntervalSinceReferenceDate: 0))
    #expect(at(anchorDay, 90, 500_000_000).date == Date(timeIntervalSinceReferenceDate: 90.5))
    #expect(
      DateTime(nearest: Date(timeIntervalSinceReferenceDate: -0.25))
        == at(anchorDay.plus(-1), 86_399, 750_000_000))
    #expect(DateTime(nearest: Date(timeIntervalSinceReferenceDate: 86_400 * 1e12)) == nil)
    #expect(at(march, 86_399, 999_999_999).moved(1) == at(march.plus(1), 0))
    #expect(at(march, 0).moved(-1) == at(march.plus(-1), 86_399, 999_999_999))
    #expect(at(march, 59) < at(march, 60) && at(march, 86_399) < at(march.plus(1), 0))
    #expect(at(march, 0, 250_000).description == "2026-03-01T00:00:00.000250")
  }

  @Test func aLowBoundPastTheLastDayIsRefused() {
    #expect(refused(at(dayLimits.last.plus(1), 0), nil)?.contains("is after") == true)
  }
}
