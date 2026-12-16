// How sure is a pass: the calendar against the leap-year rule, with more tries, other years, the
// rule's cases and every year.
import Testing

/// The seed the page's runs of `calendarFollowsTheModel` take: one whose first 1,000 tries draw
/// none of the 7 years in 3,000 the calendar gets wrong, as the page needs, and whose 10,000 find
/// one. Each seed draws its own tries, so a change to what's drawn can move it.
private let seed = "0x4"

@Suite struct CalendarPagesTests {
  @Test func theRunsAreTheHowSurePage() throws {
    try failures(
      "calendar",
      [
        Failing(name: "every-case", test: calendar("CalendarTests/everyCase()"), seed: "0x5eed"),
        Failing(
          name: "ten-thousand-tries", test: calendar("CalendarTests/calendarFollowsTheModel()"),
          seed: seed, under: ["PROPTASTIC_TRIES": "10000"]),
        Failing(
          name: "this-century-by-rule", test: calendar("CalendarTests/thisCenturyByRule()"),
          seed: "0x5eed"),
      ])
    try passes("calendar-passes", calendarPasses)
  }
}

/// The page's passes: more tries, one run explained, this century's years, the fixed calendar.
private let calendarPasses = [
  tries("ten-tries", 10), tries("a-hundred-tries", 100), tries("a-thousand-tries", 1000),
  Failing(
    name: "a-thousand-tries-explained", test: calendar("CalendarTests/calendarFollowsTheModel()"),
    seed: seed, under: ["PROPTASTIC_TRIES": "1000", "PROPTASTIC_EXPLAIN": "1"]),
  Failing(name: "this-century", test: calendar("CalendarTests/thisCentury()"), seed: "0x5eed"),
  Failing(
    name: "every-case-fixed", test: calendar("CalendarFixedTests/everyCaseFixed()"),
    seed: "0x5eed"),
  Failing(name: "every-year", test: calendar("CalendarFixedTests/everyYear()"), seed: "0x5eed"),
]

/// The calendar's test `test`, by its id.
private func calendar(_ test: String) -> String {
  "ModelsTests." + test
}

/// The calendar following its model at the page's seed, `count` tries, captured as `name`.
private func tries(_ name: String, _ count: Int) -> Failing {
  Failing(
    name: name, test: calendar("CalendarTests/calendarFollowsTheModel()"), seed: seed,
    under: ["PROPTASTIC_TRIES": "\(count)"])
}
