import Foundation
import Testing

@testable import Proptastic

/// An amount of a class of the test's own, which proptastic can't write.
final class Money: CustomStringConvertible, Sendable {
  let cents: UInt64
  init(cents: UInt64) { self.cents = cents }
  var description: String { "$0.0\(cents)" }
}

/// Money from 0 to 9 cents, written as the code that makes it.
var moneys: WrittenAs<Map<Digits, Money>> {
  Digits().map { cents in Money(cents: cents) }.writtenAs { money in "Money(cents: \(money.cents))"
  }
}

/// Why a form can't write a value.
struct Unwritable: Error {}

@Suite struct WrittenAsTests {
  /// What a failing property over `domain` reports, its check failing on any value with more than
  /// 4 cents.
  func reportedOver<D: Domain>(_ domain: D, cents: @escaping (D.Value) -> UInt64) async -> String {
    let issues = await reported { reporting in
      await forAll(domain).seed(0x5eed).check(reporting: reporting) { value in
        #expect(cents(value) < 5)
      }
    }
    return issues.only ?? ""
  }

  @Test func aValueIsPinnedAsItsFormWritesItWhereverItEndsUp() async {
    let one = await reportedOver(moneys) { money in money.cents }
    #expect(
      one.hasSuffix("counterexample: $0.05\n                 pin it: .example(Money(cents: 5))"))
    let listed = await reportedOver(lists(moneys).ofSize(2)) { list in list.map(\.cents).max() ?? 0
    }
    #expect(
      listed.hasSuffix(
        "counterexample: [_, $0.05]\n"
          + "                 pin it: .example([Money(cents: 0), Money(cents: 5)])"))
  }

  @Test func aFormOverAValueSwiftCanWriteWinsOverItsLiteral() async {
    let report = await reportedOver(Digits().writtenAs { digit in "Digit(\(digit))" }) { $0 }
    #expect(report.hasSuffix("pin it: .example(Digit(5))"))
  }

  @Test func aFormThatThrowsLeavesTheSeedToPin() async throws {
    let unwritable = Digits().map { cents in Money(cents: cents) }.writtenAs { _ -> String in
      throw Unwritable()
    }
    let report = await reportedOver(unwritable) { money in money.cents }
    #expect(
      report.hasSuffix(
        "pin it: .seed(0x5eed)  // no source form for this input\n"
          + "                 replay: PROPTASTIC_REPLAY=\(try replayToken([5]))"))
  }

  @Test func aFormIsAskedOnlyWhenAPinLineIsWritten() async {
    let asked = Seen()
    let counted = Digits().writtenAs { digit in
      asked.add("\(digit)")
      return "\(digit)"
    }
    let issues = await reported { reporting in
      await forAll(counted).tries(20).check(reporting: reporting) { _ in }
    }
    #expect(issues.isEmpty && asked.all.isEmpty)
  }

  @Test func writtenAsDrawsAndShrinksAsItsDomainDoes() {
    let plain = integers(UInt8.self).atLeast(3)
    let written = plain.writtenAs { value in "\(value)" }
    #expect(plainChoices(of: written, 7) == plainChoices(of: plain, 7))
    #expect(plainChoices(of: written, 7) != nil)
    let empty = integers(UInt8.self).atLeast(2).atMost(1)
    #expect(refusal(of: empty.writtenAs { value in "\(value)" }) == refusal(of: empty))
    #expect(refusal(of: empty) != nil)
  }
}
