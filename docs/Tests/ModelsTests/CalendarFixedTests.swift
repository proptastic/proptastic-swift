// How sure is a pass: the fixed calendar, against every case and every year.
import CalendarFixed
import Proptastic
import Testing

@Suite(.enabled(if: shownOnItsPage, "its page shows what it prints, run by its test"))
struct CalendarFixedTests {
  @Test func everyCaseFixed() async {
    await forAll(yearsAndCenturies())
      .tries(1_000)
      .follows(byRule(), isLeap)
  }

  // snippet: how-sure-every-year
  @Test func everyYear() async {
    await forAll(years())
      .exhaustively()
      .follows(leapModel(), isLeap)
  }
  // end snippet
}
