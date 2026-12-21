import Foundation
import Testing

@testable import Proptastic

/// A struct with no `description` of its own.
struct Order {
  var held: Int
  var note: String
}

/// A type whose own `description` holds a character a reader can't see.
struct Marked: CustomStringConvertible {
  var description: String { "mark\u{202e}ed" }
}

/// A struct that describes itself for debugging alone.
struct Traced: CustomDebugStringConvertible {
  var step = 1
  var debugDescription: String { "traced\u{2028}" }
}

/// A struct holding one that describes itself.
struct Holder {
  var inner: Marked
}

/// An enum with cases bare and with payloads.
enum Payment {
  case cash
  case card(String)
  case split(first: Int, second: String)
}

/// A key that describes itself.
struct Tag: Hashable, CustomStringConvertible {
  var name: String
  var description: String { name }
}

/// A class, shown as Swift describes it.
final class Account {}

@Suite struct ShownTests {
  @Test func aStringIsQuotedWithWhatCantBeSeenEscaped() {
    #expect(shown("right-to-left \u{202e} mark").flat == #""right-to-left \u{202e} mark""#)
    #expect(shown("ab".dropFirst()).flat == #""b""#)
    #expect(shown(Character("\u{2066}")).flat == #""\u{2066}""#)
  }

  @Test func numbersAndBooleansAreAsWritten() {
    #expect(shown(50).flat == "50")
    #expect(shown(-2.5).flat == "-2.5")
    #expect(shown(true).flat == "true")
  }

  /// A `Date` as `java.time` writes an instant, to the nanosecond, so a date a nanosecond or a
  /// millisecond off another never reads the same as it.
  @Test func aDateIsShownAsAnInstantToTheNanosecond() {
    let date = { (interval: Double) in shown(Date(timeIntervalSinceReferenceDate: interval)).flat }
    #expect(date(0) == "2001-01-01T00:00:00Z")
    #expect(date(1e-09) == "2001-01-01T00:00:00.000000001Z")
    #expect(date(-82838.642) == "2000-12-31T00:59:21.358Z")
    #expect(date(61.25) == "2001-01-01T00:01:01.250Z")
    #expect(date(3_600.000_25) == "2001-01-01T01:00:00.000250Z")
    #expect(date(-26_524_800) == "2000-02-29T00:00:00Z")
    #expect(shown([Date(timeIntervalSinceReferenceDate: 0.5)]).flat == "[2001-01-01T00:00:00.500Z]")
    #expect(date(-1e12) == "-29688-04-06T22:13:20Z")
    let past = Date(timeIntervalSinceReferenceDate: -1e17)
    #expect(shown(past).flat == past.description)
    #expect(instant(past) == past.description)
    #expect(instant(5) == nil)
  }

  @Test func anOptionalIsShownAsSwiftWritesIt() {
    #expect(shown(Optional("a") as Any).flat == #"Optional("a")"#)
    #expect(shown(String?.none as Any).flat == "nil")
  }

  @Test func collectionsShowEachItemTheSameWay() {
    #expect(shown(["a\n", "b"]).flat == #"["a\n", "b"]"#)
    #expect(shown(Set(["\u{85}"])).flat == #"Set(["\u{85}"])"#)
    #expect(shown(["k\u{0}": [1]]).flat == #"["k\u{0}": [1]]"#)
    #expect(shown([String: Int]()).flat == "[:]")
    #expect(shown([Int]()).flat == "[]")
  }

  @Test func aSetsItemsAndADictionarysEntriesAreInAStableOrder() {
    #expect(shown(Set([10, 9, 1, 100])).flat == "Set([1, 9, 10, 100])")
    #expect(shown(["b": [1], "a2": [2], "a10": [3]]).flat == #"["a2": [2], "a10": [3], "b": [1]]"#)
    // By the key alone: by the whole entry, `(a+, 2)` would come before `(a, 1)`.
    #expect(shown([Tag(name: "a+"): 2, Tag(name: "a"): 1]).flat == "[a: 1, a+: 2]")
  }

  @Test func bytesAreShownInHex() {
    #expect(shown([0xCA, 0xFE, 0x00] as [UInt8]).flat == "[0xCA, 0xFE, 0x00] as [UInt8]")
    #expect(shown(Optional([0x01] as [UInt8]) as Any).flat == "Optional([0x01] as [UInt8])")
  }

  @Test func floatingPointsSpecialsAreShownAsEveryEditionShowsThem() {
    #expect(shown(Double.nan).flat == "NaN")
    #expect(shown(Float.infinity).flat == "Infinity")
    #expect(shown(-Double.infinity).flat == "-Infinity")
    #expect(shown(Float(0.25)).flat == "0.25")
  }

  /// A finite `Double` or `Float` as Java prints it (decision 195), in a failure and in what its
  /// event reads alike; another floating-point type as its own `description` writes it.
  @Test func aFiniteDoubleOrFloatIsShownAsJavaShowsIt() {
    #expect(shown(1e-5).flat == "1.0E-5")
    #expect(shown(1e-5, raw: true).flat == "1.0E-5")
    #expect(shown(Float(1e7)).flat == "1.0E7")
    #expect(shown(Double.leastNonzeroMagnitude).flat == "4.9E-324")
    #expect(shown([0.0001, -0.0]).flat == "[1.0E-4, -0.0]")
    #expect(shown(Optional(2.0) as Any).flat == "Optional(2.0)")
    #expect(shown(CGFloat(0.0001)).flat == "0.0001")
  }

  @Test func aTupleShowsItsLabelsWhereItHasThem() {
    #expect(shown((1, "a")).flat == #"(1, "a")"#)
    #expect(shown((1, "it's\u{0}")).flat == #"(1, "it's\u{0}")"#)
    #expect(shown((low: 1, high: "\u{ad}")).flat == #"(low: 1, high: "\u{ad}")"#)
  }

  @Test func aStructWithNoDescriptionShowsItsFields() {
    #expect(shown(Order(held: 0, note: "a\u{2028}")).flat == #"Order(held: 0, note: "a\u{2028}")"#)
    #expect(shown(Holder(inner: Marked())).flat == #"Holder(inner: mark\u{202e}ed)"#)
    // Swift's own description writes these `\'` and `\0`: never what a failure shows.
    #expect(shown(Order(held: 1, note: "it's\u{0}")).flat == #"Order(held: 1, note: "it's\u{0}")"#)
  }

  @Test func aTypesOwnDescriptionIsShownWithWhatCantBeSeenEscaped() {
    #expect(shown(Marked()).flat == #"mark\u{202e}ed"#)
    #expect(shown(Traced()).flat == #"traced\u{2028}"#)
  }

  @Test func anEnumShowsItsCaseAndPayload() {
    #expect(shown(Payment.cash).flat == "cash")
    #expect(shown(Payment.card("\u{200f}")).flat == #"card("\u{200f}")"#)
    #expect(shown(Payment.split(first: 1, second: "b")).flat == #"split(first: 1, second: "b")"#)
    #expect(shown(Payment.card("it's\u{0}")).flat == #"card("it's\u{0}")"#)
  }

  @Test func aClassIsShownAsSwiftDescribesIt() {
    #expect(shown(Account()).flat == String(describing: Account()))
  }

  @Test func aWideValueBreaksAsSwiftFormatBreaksIt() {
    let values = (0..<3).map { 1_000_000_000_000 + $0 }
    #expect(
      shown(values).rendered(from: 0, indent: 0, width: 20)
        == "[\n    1000000000000,\n    1000000000001,\n    1000000000002,\n]")
  }
}
