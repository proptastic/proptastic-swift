// "Dates and times": the leap day, a month on and back, stepping from a weekend, a clock that
// goes backwards, and a spreadsheet's serials.
import Testing

@Suite struct DatesPagesTests {
  @Test func theFailuresAreTheDatesPages() throws {
    try failures(
      "dates",
      [
        dates("a-year-on", "aCertificateIsValidForAYear()"),
        dates("plus-months", "aMonthOnAndBackIsTheSameDay()"),
        dates("there-and-back", "steppingThereAndBackReturns()"),
        dates("clock-backwards", "aRunNeverTakesLessThanNothing()"),
        anHourLater,
        dates("importing-cells", "anImportedCellExportsAsItWas()"),
        dates("serial-nanoseconds", "aCellsDateRoundTripsToTheNanosecond()"),
      ])
  }
}

/// The reminder's, whose zone's changes of offset are the tz database's.
private var anHourLater: Failing {
  var failing = dates("an-hour-later", "aReminderComesAnHourAfterTheStart()")
  failing.tzdb = "2026f"
  return failing
}

/// The capture `name`: the dates page's failing test `test`, by its function, at seed 0x5eed.
private func dates(_ name: String, _ test: String) -> Failing {
  Failing(name: name, test: "DatesTests.DatesFailingTests/\(test)", seed: "0x5eed")
}
