import Proptastic

/// The IBAN countries, as their code then each part of the account number, its BBAN: how many
/// characters, then their kind, `n` digits, `a` capital letters, `c` either. Only countries whose
/// BBAN has no national check digit, so a validator that checks one has nothing to refuse.
let ibanCountries = [
  "DE 8n10n", "GB 4a6n8n", "NL 4a10n", "AT 5n11n", "IE 4a6n8n", "CH 5n12c", "DK 4n9n1n",
  "LU 3n13c",
]

/// The ISIN countries: those with the most securities, and XS, an international one.
let isinCountries = ["US", "GB", "DE", "FR", "JP", "CH", "XS"]

/// The fewest characters a Luhn number has, a payment card's, its check digit included.
let shortestLuhn: UInt64 = 12

/// The most characters a Luhn number has, its check digit included.
let longestLuhn: UInt64 = 19

/// The digits, as ASCII.
let digits = Array("0123456789".utf8)

/// The capital letters, as ASCII.
let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ".utf8)

/// The digits, then the capital letters, as ASCII.
let alphanumerics = digits + letters

/// A digit's worth in a Luhn sum where it's doubled: twice it, its two digits added.
let doubled = [0, 2, 4, 6, 8, 1, 3, 5, 7, 9]

/// An identifier with a check (decision 98): a body drawn by construction, then its check.
enum Identifier: CaseIterable {
  /// 12 to 19 digits, as a payment card's: digits, then the Luhn check digit.
  case luhn
  /// A country, two check digits by ISO 13616's mod 97, then the country's BBAN.
  case iban
  /// A country, nine letters or digits, then the Luhn digit of the whole, A as 10.
  case isin
  /// An ISBN-13: 978 or 979, nine digits, then the check digit, digits weighted 1 and 3.
  case isbn

  /// A body drawn from `source`: everything but the check, as Java's edition draws it.
  func body(_ source: Source) -> String {
    switch self {
    case .luhn:
      let length = shortestLuhn + source.choice(longestLuhn - shortestLuhn)
      return drawn(source, length - 1, digits)
    case .iban:
      return ibanBody(source)
    case .isin:
      let country = isinCountries[picked(source, isinCountries.count)]
      return country + drawn(source, 9, alphanumerics)
    case .isbn:
      let prefix = source.choice(1) == 0 ? "978" : "979"
      return prefix + drawn(source, 9, digits)
    }
  }

  /// `body` with its check where the format puts it.
  func withCheck(_ body: String) -> String {
    switch self {
    case .luhn:
      return body + String(luhnCheck(body))
    case .iban:
      let country = body.prefix(2)
      let bban = body.dropFirst(2)
      let check = 98 - mod97("\(bban)\(country)00")
      return "\(country)\(String(100 + check).dropFirst())\(bban)"
    case .isin:
      return body + String(luhnCheck(asDigits(body)))
    case .isbn:
      return body + String(isbnCheck(body))
    }
  }

  /// Whether `value` passes its check: it is its own body with the check that body makes.
  func valid(_ value: String) -> Bool {
    let body =
      self == .iban ? String(value.prefix(2) + value.dropFirst(4)) : String(value.dropLast())
    return withCheck(body) == value
  }
}

/// A country from `ibanCountries`, then each part of its BBAN in that part's alphabet.
func ibanBody(_ source: Source) -> String {
  let country = ibanCountries[picked(source, ibanCountries.count)]
  var body = String(country.prefix(2))
  var count: UInt64 = 0
  for kind in country.utf8.dropFirst(3) {
    switch kind {
    case UInt8(ascii: "n"): body += drawn(source, count, digits)
    case UInt8(ascii: "a"): body += drawn(source, count, letters)
    case UInt8(ascii: "c"): body += drawn(source, count, alphanumerics)
    default:
      count = count * 10 + UInt64(digit(kind))
      continue
    }
    count = 0
  }
  return body
}

/// One of `count` things, by its place: the first the simplest.
func picked(_ source: Source, _ count: Int) -> Int {
  Int(source.choice(UInt64(count - 1)))
}

/// `count` characters of `alphabet`, each its first as a counterexample shrinks.
func drawn(_ source: Source, _ count: UInt64, _ alphabet: [UInt8]) -> String {
  let characters = (0..<count).map { _ in alphabet[picked(source, alphabet.count)] }
  return ascii(characters)
}

/// The Luhn check digit of `payload`'s digits: from the right, every other one doubled, the first
/// of them the last digit's.
func luhnCheck(_ payload: String) -> Int {
  let worths = payload.utf8.reversed().enumerated().map { place, character in
    place.isMultiple(of: 2) ? doubled[digit(character)] : digit(character)
  }
  return (10 - worths.reduce(0, +) % 10) % 10
}

/// The ISBN-13 check digit of `body`'s twelve digits, weighted 1 and 3 from the left.
func isbnCheck(_ body: String) -> Int {
  let worths = body.utf8.enumerated().map { place, character in
    digit(character) * (place.isMultiple(of: 2) ? 1 : 3)
  }
  return (10 - worths.reduce(0, +) % 10) % 10
}

/// `text` with each letter as its number, A as 10 to Z as 35.
func asDigits(_ text: some StringProtocol) -> String {
  let numbers = text.utf8.map { character in
    let isLetter = character >= UInt8(ascii: "A")
    return String(isLetter ? Int(character - UInt8(ascii: "A")) + 10 : digit(character))
  }
  return numbers.joined()
}

/// The text of ASCII `characters`.
func ascii(_ characters: [UInt8]) -> String {
  String(String.UnicodeScalarView(characters.map(Unicode.Scalar.init)))
}

/// The number an ASCII digit stands for.
func digit(_ character: UInt8) -> Int {
  Int(character - UInt8(ascii: "0"))
}

/// `text`, its letters as their numbers, mod 97.
func mod97(_ text: String) -> Int {
  asDigits(text).utf8.reduce(0) { remainder, character in
    (remainder * 10 + digit(character)) % 97
  }
}
