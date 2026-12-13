import Foundation
import Testing

@testable import Proptastic

@Suite struct DayTests {
  @Test func aDayIsItsCountFrom1970AndBack() {
    #expect(Day(year: 1970, month: 1, day: 1) == Day(0))
    #expect(Day(year: 1969, month: 12, day: 31) == Day(-1))
    #expect(Day(year: 2001, month: 1, day: 1) == Day(11_323))
    #expect(Day(year: 1900, month: 1, day: 1) == Day(-25_567))
    #expect(Day(year: 2100, month: 12, day: 31) == Day(47_846))
    #expect(Day(year: 2000, month: 2, day: 29) == Day(11_016))
    #expect(Day(year: 2000, month: 3, day: 1) == Day(11_017))
    #expect(
      Day(year: 1600, month: 3, day: 1).number - Day(year: 1600, month: 2, day: 28).number == 2)
    #expect(
      Day(year: 1900, month: 3, day: 1).number - Day(year: 1900, month: 2, day: 28).number == 1)
    #expect(Day(year: 0, month: 3, day: 1) == Day(-719_468))
    #expect(Day(year: -1, month: 12, day: 31) == Day(-719_529))
    #expect(latestDay.number - earliestDay.number + 1 == 73_414)
    #expect(Day(-719_529).civil == Civil(year: -1, month: 12, day: 31))
  }

  @Test func everyDayReadsBackAsItsYearMonthAndDay() {
    let numbers = Array(stride(from: Int64(-800_000), to: 800_000, by: 997))
    for number in numbers + [-719_469, -719_468, -1, 0, 1] {
      let civil = Day(number).civil
      #expect(Day(year: civil.year, month: civil.month, day: civil.day) == Day(number))
      #expect((1...monthLength(civil.year, civil.month)).contains(civil.day))
    }
  }

  /// As Java's `LocalDate` writes it (decision 117): four digits at least, a sign before a year
  /// before 0, and `+` before one past 9999.
  @Test func aDayIsWrittenAsJavasLocalDateWritesIt() {
    #expect(anchorDay.description == "2001-01-01")
    #expect(Day(year: 987, month: 11, day: 5).description == "0987-11-05")
    #expect(Day(year: 0, month: 1, day: 1).description == "0000-01-01")
    #expect(Day(year: 9_999, month: 12, day: 31).description == "9999-12-31")
    #expect(Day(year: 10_000, month: 1, day: 1).description == "+10000-01-01")
    #expect(Day(year: 12_345, month: 6, day: 7).description == "+12345-06-07")
    #expect(Day(year: -1, month: 2, day: 28).description == "-0001-02-28")
    #expect(Day(year: -9_999, month: 1, day: 1).description == "-9999-01-01")
    #expect(Day(year: -12_345, month: 1, day: 1).description == "-12345-01-01")
  }

  @Test func theDaysOfTheWeekCountFromMonday() {
    #expect(anchorDay.weekday == 0)
    #expect(Day(0).weekday == 3)
    #expect(Day(year: 2026, month: 12, day: 6).weekday == 6)
    #expect(Day(year: 1969, month: 12, day: 28).weekday == 6)
    #expect(anchorDay.plus(-1).weekday == 6)
    #expect(anchorDay.plus(12).weekday == 5)
  }

  @Test func leapYearsMonthLengthsAndWeek53sAreTheGregorianCalendars() {
    #expect(isLeapYear(2000) && isLeapYear(2024) && isLeapYear(1600))
    #expect(!isLeapYear(1900) && !isLeapYear(2100) && !isLeapYear(2001))
    let lengths = (1...12).map { month in monthLength(2001, Int64(month)) }
    #expect(lengths == [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
    #expect(monthLength(2000, 2) == 29)
    #expect((1990...2030).filter(hasWeek53) == [1992, 1998, 2004, 2009, 2015, 2020, 2026])
    #expect(Day(year: 2000, month: 2, day: 29).isLeapDay)
    #expect(!Day(year: 2000, month: 3, day: 29).isLeapDay)
    #expect(!Day(year: 2000, month: 2, day: 28).isLeapDay)
  }

  @Test func aDayIsADatesMidnightInUTCAndBack() {
    #expect(anchorDay.date.timeIntervalSinceReferenceDate == 0)
    #expect(Day(0).date.timeIntervalSince1970 == 0)
    #expect(Day(date: Day(-1).date.addingTimeInterval(86_399.5)) == Day(-1))
    #expect(Day(date: anchorDay.date.addingTimeInterval(-0.001)) == anchorDay.plus(-1))
    #expect(Day(date: dayLimits.first.date) == dayLimits.first)
    #expect(Day(date: dayLimits.last.date.addingTimeInterval(86_000)) == dayLimits.last)
    #expect(Day(date: dayLimits.last.plus(1).date) == nil)
    #expect(Day(date: dayLimits.first.date.addingTimeInterval(-1_000)) == nil)
    #expect(Day(date: .init(timeIntervalSince1970: .nan)) == nil)
  }
}
