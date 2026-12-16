// Health checks: a filter that rejects most of what it draws, inputs too large, and a check
// allowed, with why.
import Proptastic
import Testing

/// A document format, which this page only needs to round-trip.
enum Document {
  static func format(_ text: String) -> String {
    "<doc>\(text)</doc>"
  }

  static func parse(_ formatted: String) -> String {
    let scalars = formatted.unicodeScalars.dropFirst("<doc>".count).dropLast("</doc>".count)
    return String(String.UnicodeScalarView(scalars))
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct HealthTests {
  // snippet: health-round-lots
  @Test func aRoundLotIsAWholeNumberOfHundreds() async {
    await forAll(roundLotsByFilter()).check { lot in #expect(lot % 100 == 0) }
  }
  // end snippet

  // snippet: health-large
  @Test func aDocumentSurvivesARoundTrip() async {
    await forAll(strings().ofLength(atLeast: 11_000)).check { text in
      let formatted = Document.format(text)
      #expect(Document.parse(formatted) == text)
    }
  }
  // end snippet
}

@Suite struct AllowedTests {
  // snippet: health-allowed
  @Test func aRoundLotByFilterIsAWholeNumberOfHundreds() async {
    await forAll(roundLotsByFilter())
      .allow("filter", "this page shows the filter's cost")
      .check { lot in #expect(lot % 100 == 0) }
  }
  // end snippet
}
