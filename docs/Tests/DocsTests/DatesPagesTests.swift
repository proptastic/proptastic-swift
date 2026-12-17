// "Dates and times": the leap day, stepping from a weekend, a clock that
// goes backwards, and a spreadsheet's serials.
import Testing

@Suite struct DatesPagesTests {
  @Test func theFailuresAreTheDatesPages() throws {
    try failures(
      "dates",
      [
        Failing(
          name: "a-year-on",
          test: "DatesTests.DatesFailingTests/aCertificateIsValidForAYear()",
          seed: "0x5eed"),
        Failing(
          name: "plus-months",
          test: "DatesTests.DatesFailingTests/aMonthOnAndBackIsTheSameDay()",
          seed: "0x5eed"),
        Failing(
          name: "there-and-back",
          test: "DatesTests.DatesFailingTests/steppingThereAndBackReturns()",
          seed: "0x5eed"),
        Failing(
          name: "clock-backwards",
          test: "DatesTests.DatesFailingTests/aRunNeverTakesLessThanNothing()",
          seed: "0x5eed"),
        Failing(
          name: "importing-cells",
          test: "DatesTests.DatesFailingTests/anImportedCellExportsAsItWas()",
          seed: "0x5eed"),
        Failing(
          name: "serial-nanoseconds",
          test: "DatesTests.DatesFailingTests/aCellsDateRoundTripsToTheNanosecond()",
          seed: "0x5eed"),
      ])
  }
}
