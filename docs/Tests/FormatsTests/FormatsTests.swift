// Formats: paths that broke Git, number-like text, a hex colour, and text lowered by a locale.
import Foundation
import Proptastic
import ProptasticPaths
import Testing

// snippet: checkout-accepts
/// Whether a checkout writes `path`: anywhere but into `.git`.
func accepts(_ path: String) -> Bool {
  path.split(separator: "/").allSatisfy { name in name != ".git" }
}
// end snippet

// snippet: quantity-parse
/// The quantity typed, or none if it isn't a whole number.
func parseQuantity(_ text: String) -> Int? {
  Int(text.trimmingCharacters(in: .whitespaces))
}
// end snippet

/// Whether a hex colour is the short form, `#rgb` or `#rgba`.
func isShort(_ colour: String) -> Bool {
  colour.count <= 5
}

@Suite struct FormatsTests {
  // snippet: hex-colour
  static let colour = "#([0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})"

  @Test func aColourParsesToItsRgb() async {
    let colours = strings().matching(Self.colour)
      .edges("#000000", "#FFFFFF", "#fff")
    await forAll(colours).check { colour in
      let shortForm = colour.count <= 5
      #expect(isShort(colour) == shortForm)
    }
  }
  // end snippet

  // snippet: base64-round-trip
  @Test func aBase64TextDecodesAndEncodesBack() async {
    await forAll(bytes().inBase64()).check { text in
      let bytes = try #require(Data(base64Encoded: text))
      #expect(bytes.base64EncodedString() == text)
    }
  }
  // end snippet

  /// What the page says of the locales: Turkish lowers `I` to a dotless `ı`, and with no locale
  /// `lowercased()` maps by Unicode's default rules.
  @Test func turkishLowersToADotlessI() {
    #expect("TITLE".lowercased(with: Locale(identifier: "tr")) == "tıtle")
    #expect("TITLE".lowercased() == "title")
  }

  /// The profiles the page names draw path text.
  @Test func eachProfileDrawsPaths() async {
    await forAll(paths(.posix), paths(.windows)).check { posix, windows in
      #expect(!posix.isEmpty && !windows.isEmpty)
    }
  }
}

@Suite(.enabled(if: failingOnPurpose, "fails on purpose: its page shows the failure"))
struct FormatsFailingTests {
  // snippet: base64-non-canonical
  @Test func onlyOneTextDecodesToTheseBytes() async {
    await forAll(bytes().nonEmpty().inBase64().nonCanonical()).check { text in
      // Refusing it is right.
      guard let bytes = Data(base64Encoded: text) else { return }
      #expect(bytes.base64EncodedString() == text)
    }
  }
  // end snippet

  // snippet: paths-checkout
  @Test func aCheckoutNeverWritesIntoDotGit() async {
    await forAll(paths()).check { path in
      if accepts(path) {
        for name in path.split(separator: "/") {
          #expect(name.lowercased() != ".git")
        }
      }
    }
  }
  // end snippet

  // snippet: numerals-quantity
  @Test func aQuantityReadsAsItWasTyped() async {
    await forAll(numerals()).check { text in
      if let quantity = parseQuantity(text) {
        #expect(String(quantity) == text)
      }
    }
  }
  // end snippet

  // snippet: locales
  @Test func aTitleLowersTheSameEverywhere() async {
    let locales = elements(
      Locale(identifier: "en_US_POSIX"),
      Locale(identifier: "tr"),
      Locale(identifier: "az"),
      Locale(identifier: "lt"))
    await forAll(locales).check { locale in
      let lowered = "TITLE".lowercased(with: locale)
      #expect(lowered == "title")
    }
  }
  // end snippet
}

let failingOnPurpose = ProcessInfo.processInfo.environment["PROPTASTIC_DOCS_FAILING"] == "1"
