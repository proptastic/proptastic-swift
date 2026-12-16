// How sure is a pass: a calendar that forgets every 400th year, and the leap-year rule as a model,
// an executable of this package's (`Sources/leap-model`).
import Calendar
import Foundation
import Proptastic
import Testing

// snippet: how-sure-years
/// Years from 1 to 3,000.
func years() -> some Domain<UInt32> {
  integers(UInt32.self).atLeast(1).atMost(3_000).named("year")
}
// end snippet

// snippet: how-sure-edges
/// Years from 1 to 3,000, with the rule's edges drawn often.
func yearsAndCenturies() -> some Domain<UInt32> {
  years().edges(100, 400, 1900, 2000)
}
// end snippet

/// The leap-year rule as a model with two outcomes, leap and common, the package's `leap-model`.
func leapModel() -> Model {
  command(".build/debug/leap-model")
}

/// The model with the rule's four cases as its outcomes.
func byRule() -> Model {
  command(".build/debug/leap-model", "cases")
}

/// Run with PROPTASTIC_TRIES=10, then 100: how sure a pass is. Its page's test runs it.
@Suite(.enabled(if: shownOnItsPage, "its page shows what it prints, run by its test"))
struct CalendarTests {
  // snippet: how-sure-follows
  @Test func calendarFollowsTheModel() async {
    await forAll(years()).follows(leapModel(), isLeap)
  }
  // end snippet

  // snippet: how-sure-this-century
  /// The years the app is used in: this century's.
  func yearsThisCentury() -> some Domain<UInt32> {
    integers(UInt32.self).atLeast(2001).atMost(2099).named("year")
  }

  @Test func thisCentury() async {
    let model = leapModel()
    await forAll(yearsThisCentury())
      .tries(1_000)
      .follows(model, isLeap)
  }
  // end snippet

  // snippet: how-sure-by-rule
  @Test func thisCenturyByRule() async {
    let model = byRule()
    await forAll(yearsThisCentury())
      .tries(1_000)
      .follows(model, isLeap)
  }
  // end snippet

  @Test func everyCase() async {
    // snippet: every-case
    let model = byRule()
    await forAll(yearsAndCenturies())
      .tries(1_000)
      .follows(model, isLeap)
    // end snippet
  }
}

/// Whether the properties a page shows run: only in the child process their output is taken in.
let shownOnItsPage = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
