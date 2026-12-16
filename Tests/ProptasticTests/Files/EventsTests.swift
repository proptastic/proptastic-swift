import Foundation
import Testing

@testable import Proptastic

@Suite struct EventsTests {
  @Test func aValueIsWrittenAsCompactJSONInTheOrderGiven() {
    let value = JSON.object([
      ("z", .null), ("a", .bool(true)), ("n", .number(-3)), ("s", .optional(nil)),
      ("l", .array([.bool(false), .string("x")])), ("o", .object([])),
    ])
    #expect(value.text == #"{"z":null,"a":true,"n":-3,"s":null,"l":[false,"x"],"o":{}}"#)
    #expect(JSON.optional("t").text == #""t""#)
  }

  @Test func aStringEscapesWhatJSONNeedsAndWhatCantBeSeen() {
    #expect(JSON.quoted("a\"b\\c\nd\te\rf\u{8}g\u{c}h") == #""a\"b\\c\nd\te\rf\bg\fh""#)
    #expect(JSON.quoted("\u{0}\u{1f}\u{7f}\u{85}\u{9f}") == #""\u0000\u001f\u007f\u0085\u009f""#)
    #expect(
      JSON.quoted("\u{61c}\u{200e}\u{200f}\u{2028}\u{202e}\u{2066}\u{2069}")
        == #""\u061c\u200e\u200f\u2028\u202e\u2066\u2069""#)
    #expect(
      JSON.quoted("é/😀 \u{20}\u{7e}\u{a0}\u{2027}\u{202f}") == "\"é/😀  ~\u{a0}\u{2027}\u{202f}\"")
  }

  /// The contract's whole set, by Unicode 16.0.0: format characters past the bidi controls,
  /// unassigned and private-use code points, and one past the Basic Multilingual Plane as its two
  /// surrogates'.
  @Test func aStringEscapesEveryCharacterTheContractNames() {
    #expect(JSON.quoted("\u{ad}\u{200d}\u{2065}\u{206a}") == #""\u00ad\u200d\u2065\u206a""#)
    #expect(JSON.quoted("\u{e000}\u{378}\u{fffe}") == #""\ue000\u0378\ufffe""#)
    #expect(JSON.quoted("\u{e0001}\u{10ffff}") == #""\udb40\udc01\udbff\udfff""#)
  }

  @Test func aMomentIsWrittenInUTCToTheMillisecond() {
    #expect(Event.written(Date(timeIntervalSince1970: 0)) == "1970-01-01T00:00:00.000Z")
    #expect(
      Event.written(Date(timeIntervalSince1970: 1_796_246_653.12)) == "2026-12-02T21:24:13.120Z")
    #expect(Event.written(Date(timeIntervalSince1970: -0.5)) == "1969-12-31T23:59:59.500Z")
    #expect(Event.written(Date(timeIntervalSince1970: 951_782_400)) == "2000-02-29T00:00:00.000Z")
    #expect(
      Event.written(Date(timeIntervalSince1970: 951_868_799.999)) == "2000-02-29T23:59:59.999Z")
    #expect(Event.written(Date(timeIntervalSince1970: 4_107_542_400)) == "2100-03-01T00:00:00.000Z")
    #expect(
      Event.written(Date(timeIntervalSince1970: -62_135_596_800)) == "0001-01-01T00:00:00.000Z")
  }

  @Test func everyDayOfFourHundredYearsIsTheCalendarsNext() {
    var expected = Event.Day(year: 1970, month: 1, day: 1)
    let lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    for days in 0..<146_097 {
      let found = Event.civil(days)
      #expect(found == expected)
      let leap = expected.year % 4 == 0 && (expected.year % 100 != 0 || expected.year % 400 == 0)
      let length = lengths[expected.month - 1] + (expected.month == 2 && leap ? 1 : 0)
      if expected.day < length {
        expected.day += 1
      } else if expected.month == 12 {
        expected = Event.Day(year: expected.year + 1, month: 1, day: 1)
      } else {
        expected = Event.Day(year: expected.year, month: expected.month + 1, day: 1)
      }
    }
  }

  @Test func theRunIsSixteenHexDigitsTheSameInEveryEvent() {
    #expect(Event.run.count == 16)
    #expect(Event.run.allSatisfy { $0.isHexDigit && !$0.isUppercase })
    #expect(Event.hex16(0x5eed) == "0000000000005eed")
    #expect(Event.hex16(.max) == "ffffffffffffffff")
  }

  @Test func anEventIsALineWithTheSchemaReasonAndStampFirst() throws {
    let started = Date(timeIntervalSince1970: 0)
    let event = Event(
      reason: "property-passed",
      stamp: .init(property: "sum()", run: "00000000000000ab", started: started),
      fields: [("tries", .number(100))])
    #expect(
      event.line
        == #"{"schema":"proptastic.events/v1","reason":"property-passed","edition":"swift","property":"sum()","run":"00000000000000ab","started":"1970-01-01T00:00:00.000Z","tries":100}"#
    )
    let dir = scratch()
    try event.write(in: dir, of: "M.S/sum()")
    let file = dir.appendingPathComponent("events/\(Names.name("M.S/sum()")).json")
    #expect(Event.file(in: dir, of: "M.S/sum()") == file)
    #expect(contents(file) == event.line + "\n")
    #expect(Event.Stamp(property: "p", started: started).run == Event.run)
  }

  /// A test's display name follows the property, only where it has one (decision 180).
  @Test func anEventCarriesTheDisplayNameAfterTheProperty() {
    let event = Event(
      reason: "property-failed",
      stamp: .init(
        property: "Outer.Inner/sum()", displayName: "sums \u{202e}", run: "00000000000000ab",
        started: Date(timeIntervalSince1970: 0)),
      fields: [])
    #expect(
      event.line
        == #"{"schema":"proptastic.events/v1","reason":"property-failed","edition":"swift","property":"Outer.Inner/sum()","displayName":"sums \u202e","run":"00000000000000ab","started":"1970-01-01T00:00:00.000Z"}"#
    )
  }

  @Test func integerDivisionRoundsDown() {
    #expect(7.floorDivided(by: 2) == 3)
    #expect((-7).floorDivided(by: 2) == -4)
    #expect((-8).floorDivided(by: 2) == -4)
    #expect((-7).floorModulo(2) == 1)
    #expect(7.floorModulo(2) == 1)
  }

  @Test func anEventThatCantBeWrittenSaysSo() throws {
    let dir = scratch()
    try written("a file", to: dir.appendingPathComponent("taken"))
    let event = Event(
      reason: "property-passed", stamp: .init(property: "p", started: Date()), fields: [])
    let events = dir.appendingPathComponent("taken/events")
    #expect(throws: FileError(events, "can't be made")) {
      try event.write(in: dir.appendingPathComponent("taken"), of: "p")
    }
  }
}
