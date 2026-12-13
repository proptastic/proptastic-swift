import Foundation
import Testing

@testable import Proptastic
@testable import ProptasticSerials

/// The day `day` of `month` in `year`.
private func on(_ year: Int64, _ month: Int64, _ day: Int64) -> Day {
  Day(year: year, month: month, day: day)
}

/// `day`'s midnight in UTC, `hours` after it.
private func utc(_ day: Day, hours: Double = 0) -> Date {
  day.date.addingTimeInterval(hours * 3_600)
}

/// `day` at `hours` past midnight.
private func at(_ day: Day, hours: Int64 = 0) -> DateTime {
  DateTime(day: day, nanos: hours * 3_600 * 1_000_000_000)
}

/// What each golden's choices draw from `domain`, `max` for the largest choice, as Java's
/// edition printed them.
private func draws(_ domain: InSerials, _ goldens: [(String, Double)]) throws {
  for (choices, wanted) in goldens {
    let text = choices.replacingOccurrences(of: "max", with: "\(UInt64.max)")
    #expect(try replayed(domain, text).value == wanted, "\(choices)")
  }
}

@Suite struct SerialsTests {
  /// A serial no date gives has none: Excel 1900's 60, a fraction past a day, and one that's not a
  /// number; and Excel 1900's 0, a day before its first, 1 January 1900 (decision 85).
  @Test func aSerialNoDateGivesHasNone() {
    #expect(Serial.excel1900.dateTime(at: 0) == nil)
    #expect(Serial.excel1900.dateTime(at: 0.5) == nil)
    #expect(Serial.excel1900.dateTime(at: 1) == at(on(1_900, 1, 1)))
    #expect(Serial.excel1900.dateTime(at: 60) == nil)
    #expect(Serial.excel1900.dateTime(at: 61) == at(on(1_900, 3, 1)))
    #expect(Serial.excel1900.dateTime(at: 59) == at(on(1_900, 2, 28)))
    #expect(Serial.excel1904.dateTime(at: 0) == at(on(1_904, 1, 1)))
    #expect(Serial.excel1904.dateTime(at: -1) == nil)
    #expect(Serial.oleAutomation.dateTime(at: -657_434) == at(on(100, 1, 1)))
    #expect(Serial.oleAutomation.dateTime(at: -657_435) == nil)
    #expect(Serial.oleAutomation.dateTime(at: .nan) == nil)
    #expect(Serial.oleAutomation.dateTime(at: 1e7)?.day == oleZero.plus(10_000_000))
    #expect(Serial.oleAutomation.serial(of: at(oleZero, hours: 6)) == 0.25)
    #expect(Serial.oleAutomation.dateTime(at: .infinity) == nil)
    #expect(Serial.oleAutomation.dateTime(at: 1e7 + 1) == nil)
    #expect(Serial.oleAutomation.dateTime(at: -1e7 - 1) == nil)
    #expect(Serial.oleAutomation.dateTime(at: 2.9999999999999996) == nil)
  }

  /// Each system's edges, within a range and without.
  @Test func theEdgesAreTheOnesTheRangeReaches() {
    let wide = on(1_899, 12, 1)...on(1_905, 1, 1)
    #expect(Serial.excel1900.edges(within: wide, times: false) == [60, 0, 59, 61, 1_462])
    #expect(Serial.excel1904.edges(within: wide, times: false) == [0])
    #expect(Serial.oleAutomation.edges(within: wide, times: true) == [-1.25, -1, 0])
    #expect(Serial.oleAutomation.edges(within: wide, times: false) == [-1, 0])
    #expect(Serial.excel1900.edges(within: march1900...on(1_900, 3, 31), times: false) == [61])
    #expect(
      Serial.excel1900.edges(within: on(1_900, 2, 28)...march1900, times: false) == [60, 59, 61])
    #expect(
      Serial.excel1900.edges(within: on(1_900, 2, 28)...on(1_900, 2, 28), times: false) == [59])
    let later = on(1_904, 1, 2)...on(2_000, 1, 1)
    #expect(Serial.excel1900.edges(within: later, times: true).isEmpty)
    #expect(Serial.excel1904.edges(within: later, times: true).isEmpty)
    #expect(Serial.oleAutomation.edges(within: oleZero...oleZero, times: true) == [0])
    let before = oleZero.plus(-1)
    #expect(Serial.oleAutomation.edges(within: before...before, times: true) == [-1.25, -1])
  }

  /// What Java's `dates().inSerials(…)` draws from each text's choices: the date's choices, then
  /// whether a serial edge takes its place, and which.
  @Test func aDatesSerialDrawsFromItsChoicesAsJavasEditionDoes() throws {
    try draws(
      dates().inSerials(.excel1900),
      [
        ("", 36_892), ("0 1", 36_893), ("0 2 0", 36_891), ("0 0 1 0", 60), ("0 0 1 1", 0),
        ("0 0 1 2", 59), ("0 0 1 3", 61), ("0 0 1 4", 1_462), ("1 0 1 1", 60), ("0 max", 1),
      ])
    try draws(
      dates().inSerials(.excel1904),
      [("", 35_430), ("0 1", 35_431), ("0 0 1 0", 0), ("0 max", 71_953)])
    try draws(dates().inSerials(.oleAutomation), [("", 36_892), ("0 0 1 0", 36_892), ("0 max", 2)])
    let later = dates().atLeast(utc(on(2_000, 1, 1))).inSerials(.excel1900)
    try draws(later, [("", 36_892), ("0 1", 36_893)])
    let refined = dates().excluding(.saturday).inSerials(.excel1900)
    try draws(refined, [("", 36_892), ("0 2 0", 36_891), ("0 0 1 0", 60)])
    let near = dates().atLeast(utc(on(1_899, 12, 1))).atMost(utc(on(1_900, 2, 1)))
    try draws(
      near.inSerials(.oleAutomation), [("", 33), ("0 0 1 0", -1), ("0 0 1 1", 0), ("0 3 0", 30)])
  }

  /// What Java's `dateTimes().inSerials(…)` draws, its times' edges too.
  @Test func aDateTimesSerialDrawsFromItsChoicesAsJavasEditionDoes() throws {
    try draws(
      dateTimes().inSerials(.oleAutomation),
      [("", 36_892), ("0 0 43200 0", 36_892.5), ("0 max 0 0", 2)])
    let near = dateTimes().atLeast(utc(on(1_899, 12, 29))).atMost(utc(on(1_900, 1, 2)))
    try draws(
      near.inSerials(.oleAutomation),
      [
        ("", 3), ("0 1 0 0 1 0", -1.25), ("0 1 0 0 1 1", -1), ("0 1 0 0 1 2", 0),
        ("0 1 0 0 1 3", 2), ("0 1 0 0 1 4", 2.5), ("0 1 0 0 1 5", 2.000000011574074),
        ("0 1 0 0 1 6", 2.9999999953703704), ("0 1 21600 0 0", 2.25), ("0 4 21600 0 0", -1.25),
        ("0 4 0 0 0", -1),
      ])
    try draws(
      dateTimes().atMost(utc(on(1_900, 3, 5))).inSerials(.excel1900),
      [
        ("", 65), ("0 1 0 0 1 0", 60), ("0 1 0 0 1 4", 64), ("0 1 0 0 1 6", 64.00000001157407),
        ("0 1 0 0 1 7", 64.99999999537037), ("0 1 43200 0 0", 64.5),
      ])
    let from = dateTimes().atLeast(utc(on(1_950, 6, 1), hours: 6)).inSerials(.excel1904)
    try draws(from, [("", 35_430)])
  }

  /// A serial's plain choices are its date's, then no edge; one no date gives has none, and a
  /// date's serial at a time other than midnight has none either.
  @Test func aSerialsPlainChoicesAreItsDatesThenNoEdge() {
    let excel = dates().inSerials(.excel1900)
    #expect(excel.plainChoices(of: 36_893) == [0, 1, 0])
    #expect(excel.plainChoices(of: 60) == nil)
    #expect(excel.plainChoices(of: 0) == nil)
    #expect(excel.plainChoices(of: 36_893.5) == nil)
    #expect(dates().inSerials(.oleAutomation).plainChoices(of: 36_893) == [0, 1])
    let times = dateTimes().inSerials(.oleAutomation)
    #expect(times.plainChoices(of: 36_892.5) == [0, 0, 43_200, 0, 0])
  }

  /// An edge says its choices, the date's then the pick among the edges, and its plain ones where
  /// a real date has it.
  @Test func anEdgeSaysItsPickAndItsPlainChoices() throws {
    let near = dates().atLeast(utc(on(1_900, 1, 1))).atMost(utc(on(1_904, 1, 1)))
    let excel = near.inSerials(.excel1900)
    let source = Source.replay(try Choices(parsing: "0 0 1 2"))
    #expect(source.draw(excel) == 59)
    #expect(source.typed.plain.map { plain in Choices(plain).text } == "0/0 1402/1460 0/0")
    #expect(try replayed(excel, "0 0 1 2").choices == "0/0 0/1460 1/1 2/4")
    // An edge no real date gives says none.
    let fictitious = Source.replay(try Choices(parsing: "0 0 1 0"))
    #expect(fictitious.draw(excel) == 60)
    #expect(fictitious.typed.plain == nil)
  }

  /// A low bound said with a time keeps the time where the system holds its day.
  @Test func aLowBoundsTimeIsKeptWhereTheSystemHoldsItsDay() throws {
    let morning = dateTimes().atLeast(utc(on(1_950, 6, 1), hours: 6))
      .atMost(utc(on(1_950, 6, 3)))
    try draws(morning.inSerials(.excel1904), [("0 max 0 0 0", 16_953.25)])
    try draws(
      dateTimes().inSerials(.excel1904), [("0 70860 0 0 0", 0), ("0 70862 0 0 0", 70_862)])
  }

  @Test func aRangePastWhatTheSystemHoldsIsRefused() async throws {
    let early = dates().atLeast(utc(on(1_899, 1, 1)))
    #expect(
      early.inSerials(.excel1900).values.refusal
        == "proptastic: dates().atLeast(1899-01-01).inSerials(.excel1900) draws dates from "
        + "1900-01-01 to 9999-12-31, which Excel 1900 holds; bound them within it")
    #expect(dates().atLeast(utc(on(1_899, 1, 1))).inSerials(.oleAutomation).values.refusal == nil)
    let late = dates().atLeast(utc(on(9_999, 6, 1)))
    #expect(late.inSerials(.excel1904).values.refusal?.contains("Excel 1904 holds") == true)
    let latest = dates().atLeast(utc(on(1_904, 1, 1))).atMost(utc(lastDay))
    #expect(latest.inSerials(.excel1904).values.refusal == nil)
    #expect(dateTimes().atLeast(utc(on(1_903, 1, 1))).inSerials(.excel1904).values.refusal != nil)
    // A domain refused already keeps its own reason.
    let backwards = dates().atLeast(utc(on(2_001, 1, 2))).atMost(utc(on(2_001, 1, 1)))
    let reason = try #require(backwards.inSerials(.oleAutomation).values.refusal)
    #expect(reason.contains("is after"))
    // A property over it says why in place of running.
    let issues = await reported { reporting in
      await forAll(early.inSerials(.oleAutomation), early.inSerials(.excel1900))
        .check(reporting: reporting) { _, _ in }
    }
    #expect(issues.only?.hasSuffix("which Excel 1900 holds; bound them within it") == true)
  }

  @Test func aFailureShrinksWithItsDate() async {
    let issues = await reported { reporting in
      let serials = forAll(dates().inSerials(.excel1904)).seed(0x5eed)
      await serials.check(reporting: reporting) { serial in #expect(serial < 0) }
    }
    #expect(issues.only?.contains("counterexample: 35430.0\n") == true, "\(issues)")
  }
}
