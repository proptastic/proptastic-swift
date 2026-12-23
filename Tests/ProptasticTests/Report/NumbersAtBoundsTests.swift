import Foundation
import Testing

@testable import Proptastic

/// The steps of a purse that pays out whatever it's asked for, as long as the amount fits a
/// `UInt32` with a cent to spare.
private func payouts() -> Steps<Purse> {
  steps { Purse() }
    .step("pay", integers(UInt32.self)) { _, amount in
      #expect(!amount.addingReportingOverflow(1).overflow)
    }
}

/// Whole failures whose number is at its bound or near a power of two (decision 188): the
/// counterexample line and the pin line name it, and the event's values keep it in decimal.
@Suite struct NumbersAtBoundsTests {
  @Test func aCounterexampleAtABoundIsNamedByIt() async throws {
    let package = try Package()
    let issues = await reported { reporting in
      let property = forAll(integers(Int32.self).named("count")).seed(0x5eed)
      await property.check(reporting: reporting, keeping: package.origin) { count in
        #expect(!count.addingReportingOverflow(1).overflow)
      }
    }
    let lines = try #require(issues.only).split(separator: "\n").suffix(2)
    #expect(
      Array(lines) == [
        "  shrunk counterexample: count = Int32.max",
        "                 pin it: .example(Int32.max)",
      ])
    let event = try package.event()
    let counterexample = try #require(event["counterexample"] as? [String: Any])
    #expect(counterexample["text"] as? String == "count = Int32.max")
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.map { $0["text"] as? String } == ["2147483647"])
    #expect(values.map { $0["name"] as? String } == ["count"])
    #expect(event["pin"] as? String == ".example(Int32.max)")
  }

  @Test func numbersAreNamedUnlessSaidToBeInDecimal() throws {
    #expect(try Settings(environment: [:]).namesNumbers)
    #expect(try Settings(environment: ["PROPTASTIC_NUMBERS": "named"]).namesNumbers)
    #expect(!(try Settings(environment: ["PROPTASTIC_NUMBERS": "decimal"]).namesNumbers))
    #expect(
      throws: SettingError(
        "proptastic: PROPTASTIC_NUMBERS is hex, and takes named or decimal: how a failure writes "
          + "a whole number at its type's bound or near a power of two")
    ) {
      try Settings(environment: ["PROPTASTIC_NUMBERS": "hex"])
    }
  }

  @Test(arguments: [
    (UInt64.max, "18446744073709551615", "18446744073709551615 as UInt64"),
    (1 << 32, "4294967296", "4294967296 as UInt64"),
  ])
  func askedForDecimalANumberIsInDecimal(most: UInt64, shown: String, pin: String) async throws {
    let issues = await reported { reporting in
      let property = forAll(integers(UInt64.self).named("count")).seed(0x5eed)
      let launch: Launch = ["PROPTASTIC_NUMBERS": "decimal"]
      await property.check(reporting: reporting, launch: launch) { count in
        #expect(count < most)
      }
    }
    let lines = try #require(issues.only).split(separator: "\n").suffix(2)
    #expect(
      Array(lines) == [
        "  shrunk counterexample: count = \(shown)",
        "                 pin it: .example(\(pin))",
      ])
  }

  @Test func aCounterexampleNextToAPowerOfTwoIsInHex() async throws {
    let issues = await reported { reporting in
      let property = forAll(integers(Int64.self).named("millis")).seed(0x5eed)
      await property.check(reporting: reporting) { millis in
        #expect(Int32(exactly: millis) != nil)
      }
    }
    let lines = try #require(issues.only).split(separator: "\n").suffix(2)
    #expect(
      Array(lines) == [
        "  shrunk counterexample: millis = 0x8000_0000",
        "                 pin it: .example(0x8000_0000 as Int64)",
      ])
  }

  @Test func aStepsNumberIsNamedWhereItsShownAndInDecimalInItsEvent() async throws {
    let package = try Package()
    _ = await reported { reporting in
      await forAll(payouts()).seed(0x5eed).check(reporting: reporting, keeping: package.origin)
    }
    let failed = try package.event()
    #expect(failed["assertion"] as? String == "step 1 failed: pay(UInt32.max)")
    #expect(failed["pin"] as? String == #".example(step("pay", UInt32.max))"#)
    let counterexample = try #require(failed["counterexample"] as? [String: Any])
    #expect(counterexample["text"] as? String == "1. pay(UInt32.max)")
    let values = try #require(counterexample["values"] as? [[String: Any]])
    #expect(values.map { $0["text"] as? String } == ["1. pay(4294967295)"])
  }

  @Test func aStepThatKeepsHandlesKeepsThemInItsEventsTextToo() {
    let said = said("open", [UInt32.max])
    let account = KeptHandle(name: "account", number: 1)
    let card = KeptHandle(name: "card", number: 2)
    let one = said.keeping([account])
    #expect(one.text(raw: false) == "let account1 = open(UInt32.max)")
    #expect(one.text(raw: true) == "let account1 = open(4294967295)")
    let two = said.keeping([account, card])
    #expect(two.text(raw: true) == "open(4294967295)  // keeps account1, card2")
    #expect(said.keeping([]).text(raw: true) == "open(4294967295)")
  }

  @Test func stepsOnThreadsAreInDecimalInTheirEventsText() {
    let first = said("open", [Int64.max])
    let threads = [[said("pay", [UInt32.max])], [said("pay", [1 << 40])]]
    let events: [Move] = [.started(thread: 0, number: 1), .started(thread: 1, number: 1)]
    let shown = Interleaving(events: events, first: [first], threads: threads, line: nil, key: nil)
    let trace = Trace(taken: [], state: nil, ending: .failed, threads: shown)
    #expect(
      trace.text(raw: true) == """
        first
        1. open(9223372036854775807)
        thread 1             thread 2
        1. pay(4294967295)
                             1. pay(1099511627776)
        """)
    #expect(trace.text.contains("1. pay(UInt32.max)"))
    #expect(trace.text.contains("1. pay(0x100_0000_0000)"))
  }
}
