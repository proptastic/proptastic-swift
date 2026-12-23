import Testing

@testable import Proptastic
@testable import ProptasticIdentifiers

/// What a property over `domain` that fails on every value shrinks to from seed 0x5eed: its
/// failure's report.
func smallest(_ domain: some Domain<String>) async -> String {
  let issues = await reported { reporting in
    await forAll(domain).seed(0x5eed).check(reporting: reporting) { value in
      #expect(value.isEmpty)
    }
  }
  return issues.only ?? ""
}

/// Choices as their text, each value given as many times as it says.
func runs(_ values: [(value: UInt64, count: Int)]) -> String {
  values.flatMap { run in Array(repeating: String(run.value), count: run.count) }
    .joined(separator: " ")
}

/// The Luhn check, written apart from the module's: the sum's last digit is 0.
func luhnPasses(_ digits: String) -> Bool {
  let worths = digits.reversed().enumerated().map { place, character in
    let digit = character.wholeNumberValue ?? 0
    let twice = digit * 2
    return place % 2 == 1 ? (twice > 9 ? twice - 9 : twice) : digit
  }
  return worths.reduce(0, +) % 10 == 0
}

/// `text` with each letter as its number, base 36's digits.
func inDigits(_ text: some StringProtocol) -> String {
  text.map { character in String(Int(String(character), radix: 36) ?? 0) }.joined()
}

/// ISO 13616's check, written apart: the rearranged IBAN, letters as numbers, mod 97 is 1.
func ibanPasses(_ iban: String) -> Bool {
  let moved = inDigits(iban.dropFirst(4) + iban.prefix(4))
  return moved.reduce(0) { remainder, digit in (remainder * 10 + (digit.wholeNumberValue ?? 0)) % 97
  }
    == 1
}

/// The ISBN-13 check, written apart: the digits weighted 1 and 3 sum to a multiple of 10.
func isbnPasses(_ isbn: String) -> Bool {
  let worths = isbn.enumerated().map { place, character in
    (character.wholeNumberValue ?? 0) * (place % 2 == 0 ? 1 : 3)
  }
  return worths.reduce(0, +) % 10 == 0
}

@Suite struct IdentifiersTests {
  @Test func luhnNumbersPassTheirCheckAndAreAPaymentCardsLength() async throws {
    let drawn = sampled(luhnNumbers(), seed: 0x5eed, count: 300)
    #expect(drawn.allSatisfy(luhnPasses))
    #expect(Set(drawn.map(\.count)) == Set(12...19))
    #expect(await smallest(luhnNumbers()).contains("counterexample: \"000000000000\"\n"))
  }

  @Test func ibansPassTheirCheckEachCountryAtItsOwnLength() async throws {
    let drawn = sampled(ibans(), seed: 0x5eed, count: 300)
    #expect(drawn.allSatisfy(ibanPasses))
    let lengths = Set(drawn.map { iban in "\(iban.prefix(2)) \(iban.count)" })
    #expect(
      lengths == ["AT 20", "CH 21", "DE 22", "DK 18", "GB 22", "IE 22", "LU 20", "NL 18"])
    // Shrinking raises a choice only as one before it drops, and the country comes first: from most
    // seeds it reaches the Dutch one, which has the fewest characters to draw, and from others the
    // German one, lowered first.
    let found = await smallest(ibans())
    #expect(
      found.contains("counterexample: \"NL54AAAA0000000000\"\n")
        || found.contains("counterexample: \"DE36000000000000000000\"\n"), "\(found)")
  }

  @Test func aBBANDrawsEachPartInItsOwnAlphabet() throws {
    // GB 4a6n8n: four letters, then fourteen digits, each the last of its alphabet.
    let britain = try replayed(ibans(), runs([(1, 1), (25, 4), (9, 14)]))
    #expect(britain.value == "GB10ZZZZ99999999999999")
    #expect(britain.choices.hasPrefix("1/7 25/25 "))
    // CH 5n12c: five digits, then twelve letters or digits.
    let swiss = try replayed(ibans(), runs([(5, 1), (1, 5), (35, 12)]))
    #expect(swiss.value == "CH4511111ZZZZZZZZZZZZ")
    #expect(ibanPasses(swiss.value))
    // DK 4n9n1n: a part of one digit, after one of nine.
    #expect(try replayed(ibans(), runs([(6, 1), (9, 14)])).value == "DK6999999999999999")
  }

  @Test func isinsAndISBNsPassTheirChecks() async throws {
    let drawnISINs = sampled(isins(), seed: 0x5eed, count: 300)
    #expect(drawnISINs.allSatisfy { isin in luhnPasses(inDigits(isin)) && isin.count == 12 })
    #expect(Set(drawnISINs.map { isin in String(isin.prefix(2)) }) == Set(isinCountries))
    #expect(try replayed(isins(), "6 35").value == "XSZ000000008")
    let drawnISBNs = sampled(isbns(), seed: 0x5eed, count: 100)
    #expect(drawnISBNs.allSatisfy { isbn in isbnPasses(isbn) && isbn.count == 13 })
    #expect(Set(drawnISBNs.map { isbn in String(isbn.prefix(3)) }) == ["978", "979"])
    #expect(await smallest(isbns()).contains("counterexample: \"9780000000002\"\n"))
  }

  @Test func anIdentifierDrawsItsBodyAsJavasEditionDoes() throws {
    let simplest = try replayed(luhnNumbers(), "")
    #expect(simplest.value == "000000000000")
    #expect(simplest.choices == "0/7" + String(repeating: " 0/9", count: 11))
    #expect(try replayed(luhnNumbers(), "7").value.count == 19)
    #expect(try replayed(luhnNumbers(), "0 7 9 9 2 7 3 9 8 7 1 0").value == "799273987104")
    #expect(try replayed(isbns(), "1").value == "9790000000001")
  }

  @Test func aMistypedIdentifierIsOneCharacterOffAndFailsItsCheck() {
    let checks: [(Identifier, (String) -> Bool)] = [
      (.luhn, luhnPasses), (.iban, ibanPasses),
      (.isin, { isin in luhnPasses(inDigits(isin)) }), (.isbn, isbnPasses),
    ]
    for (identifier, passes) in checks {
      let domain = Identifiers(identifier: identifier, isMistyped: false).mistyped()
      for typed in sampled(domain, seed: 0x5eed, count: 40) {
        #expect(!identifier.valid(typed) && !passes(typed), "\(typed)")
        #expect(oneOff(identifier, typed), "\(typed) is one character off")
      }
    }
  }

  @Test func aMistypedCharacterIsAnotherOfItsKindAsFarAlongAsDrawn() throws {
    // The first digit, one along.
    let first = try replayed(luhnNumbers().mistyped(), "")
    #expect(first.value == "100000000000")
    #expect(first.choices.hasSuffix(" 0/11 0/8"))
    // The last digit, the check, nine along: from 0 round to 9.
    let last = runs([(0, 12), (11, 1), (8, 1)])
    #expect(try replayed(luhnNumbers().mistyped(), last).value == "000000000009")
    // A letter of a Dutch bank code, from A three along to D.
    let dutch = try replayed(ibans().mistyped(), runs([(2, 1), (0, 14), (4, 1), (2, 1)]))
    #expect(dutch.value == "NL54DAAA0000000000")
    #expect(dutch.choices.hasSuffix(" 4/17 2/24"))
  }

  @Test func aChangeItsCheckMissesIsPassedOverForTheNext() throws {
    let choices = try Choices(parsing: "1 0")
    let missed = Source.replay(choices)
    #expect(mistype(missed, "A0") { typed in typed == "A1" || typed == "A2" } == "A3")
    #expect(missed.rejected == nil)
    // One that no change at its place makes fail is discarded, as a filter discards one.
    let refused = Source.replay(choices)
    #expect(mistype(refused, "A0") { _ in true } == "A0")
    #expect(refused.rejected == "`.mistyped()`")
    // Each other digit is tried, but never the one drawn, even where the check would refuse it.
    let itself = Source.replay(choices)
    _ = mistype(itself, "A0") { typed in typed != "A0" }
    #expect(itself.rejected == "`.mistyped()`")
  }

  /// Whether one character of `typed`, put right, makes it pass `identifier`'s check.
  func oneOff(_ identifier: Identifier, _ typed: String) -> Bool {
    let characters = Array(typed)
    return characters.indices.contains { at in
      (Array("0123456789") + Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")).contains { other in
        var fixed = characters
        fixed[at] = other
        return identifier.valid(String(fixed))
      }
    }
  }
}
