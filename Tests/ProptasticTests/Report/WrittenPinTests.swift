import Foundation
import Testing

@testable import Proptastic

/// A side that describes itself, so its case's name can't be read.
enum Side: CustomStringConvertible {
  case buy
  var description: String { "BUY" }
}

/// A struct that reflects itself otherwise than by its fields.
struct Reflecting: CustomReflectable {
  var held = 1
  var customMirror: Mirror { Mirror(self, children: ["other": 2], displayStyle: .struct) }
}

/// An enum that reflects itself otherwise than by its case.
enum Reflected: CustomReflectable {
  case one(Int)
  var customMirror: Mirror { Mirror(self, children: ["two": 2], displayStyle: .enum) }
}

/// A type that holds another.
enum Outer {
  /// A type named from the one it's in.
  struct Inner {
    var held: Int
  }
}

/// `value` as a pin line writes it, flat; nil when it has no source form.
func written(_ value: Any) -> String? {
  Writer().source(value)?.flat
}

@Suite struct WrittenPinTests {
  @Test func integersAreWrittenWithTheirTypeButIntsAndTheBoundsByName() {
    #expect(written(50) == "50")
    #expect(written(Int.min) == "Int.min")
    #expect(written(Int64(-50)) == "-50 as Int64")
    #expect(written(Int64.min) == "Int64.min")
    #expect(written(Int64.max) == "Int64.max")
    #expect(written(UInt64.min) == "0 as UInt64")
    #expect(written(UInt8.max) == "255 as UInt8")
  }

  @Test func floatingPointIsWrittenWithItsTypeButDoublesAndItsSpecialsByName() {
    #expect(written(1.5) == "1.5")
    #expect(written(Float(-1.5)) == "-1.5 as Float")
    #expect(written(Double.nan) == "Double.nan")
    #expect(written(Double.infinity) == "Double.infinity")
    #expect(written(-Float.infinity) == "-Float.infinity")
  }

  @Test func aSubnormalIsReadFromItsTextAsItsLiteralWarns() {
    #expect(written(Float.leastNonzeroMagnitude) == #"Float("1e-45")!"#)
    #expect(written(-Float.leastNormalMagnitude.nextDown) == #"Float("-1.1754942e-38")!"#)
    #expect(written(Float.leastNormalMagnitude) == "1.1754944e-38 as Float")
    #expect(written(Float(0)) == "0.0 as Float")
    #expect(written(Double.leastNonzeroMagnitude) == #"Double("5e-324")!"#)
    #expect(written(Double.leastNormalMagnitude) == "2.2250738585072014e-308")
  }

  @Test func textAndTruthAreWrittenAsTheirLiterals() {
    #expect(written("a\u{202e}\"") == #""a\u{202e}\"""#)
    #expect(written(Character("x")) == #""x""#)
    #expect(written(false) == "false")
  }

  @Test func bytesAreWrittenInHexAndOtherArraysItemByItem() {
    #expect(written([0xCA, 0x0E] as [UInt8]) == "[0xCA, 0x0E] as [UInt8]")
    #expect(written([UInt8]()) == "[] as [UInt8]")
    #expect(written([Int]()) == "[]")
    #expect(written([Int64(1), 2]) == "[1 as Int64, 2 as Int64]")
  }

  @Test func setsAndDictionariesAreWrittenInAStableOrder() {
    #expect(written(Set([10, 2, 1])) == "Set([1, 2, 10])")
    #expect(written(["b": 1, "a10": 2, "a9": 3]) == #"["a9": 3, "a10": 2, "b": 1]"#)
    #expect(written([String: Int]()) == "[:]")
  }

  @Test func optionalsAndTuplesAreWrittenAsSwiftWritesThem() {
    #expect(written(Optional(Int64(5)) as Any) == "Optional(5 as Int64)")
    #expect(written(Int?.none as Any) == "nil")
    #expect(written([nil, "X"] as [String?]) == #"[nil, Optional("X")]"#)
    #expect(written((low: 1, high: "a")) == #"(low: 1, high: "a")"#)
    #expect(written((1, 2)) == "(1, 2)")
  }

  @Test func anOptionalHoldingAnOptionalIsWrittenAsSomeAsOptionalOfNilBuildsNil() {
    #expect(written(Int??.some(nil) as Any) == ".some(nil)")
    #expect(written(Int???.some(.some(nil)) as Any) == ".some(.some(nil))")
    #expect(written(Int??.some(5) as Any) == ".some(Optional(5))")
    #expect(written(Int??.none as Any) == "nil")
  }

  @Test func aStructIsBuiltByItsFieldsAndNamedAsTheTestNamesIt() {
    #expect(written(Order(held: 0, note: "a")) == #"Order(held: 0, note: "a")"#)
    #expect(written(Holder(inner: Marked())) == "Holder(inner: Marked())")
    #expect(written(Outer.Inner(held: 1)) == "Outer.Inner(held: 1)")
    struct Local { var held = 2 }
    #expect(written(Local()) == "Local(held: 2)")
  }

  @Test func anEnumIsItsCaseAfterADot() {
    #expect(written(Payment.cash) == ".cash")
    #expect(written(Payment.card("x")) == #".card("x")"#)
    #expect(written(Payment.split(first: 1, second: "b")) == #".split(first: 1, second: "b")"#)
  }

  @Test func foundationsValuesAreBuiltExactly() throws {
    #expect(
      written(Date(timeIntervalSinceReferenceDate: 0.5))
        == "Date(timeIntervalSinceReferenceDate: 0.5)")
    let uuid = try #require(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"))
    #expect(written(uuid) == #"UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")!"#)
    #expect(written(try #require(Decimal(string: "-1.25"))) == #"Decimal(string: "-1.25")!"#)
    #expect(
      written(Duration.milliseconds(-1500))
        == "Duration(secondsComponent: -1, attosecondsComponent: -500000000000000000)")
  }

  @Test func whatCantBeWrittenMakesWhatHoldsItUnwritten() {
    let account = Account()
    let unwritten: [Any] = [
      account, [account], Set([Side.buy]), ["a": account], [Side.buy: 1], Optional(account) as Any,
      (1, account), Wrapping(inner: account), Wrapped.held(account), Side.buy, Reflecting(),
      Reflected.one(1),
    ]
    for value in unwritten {
      #expect(written(value) == nil, "\(value)")
    }
  }

  @Test func whatWrittenAsNotedIsWrittenAsItSaid() {
    let notes = [
      Note(kind: ObjectIdentifier(Int.self), shown: "7", source: "seven"),
      Note(kind: ObjectIdentifier(Int.self), shown: "8", source: nil),
    ]
    let writer = Writer(notes: notes)
    #expect(writer.source([7, 9])?.flat == "[seven, 9]")
    #expect(writer.source(Int64(7))?.flat == "7 as Int64")
    #expect(writer.source([7, 8]) == nil)
  }

  @Test func digitsOrderByTheirValueAndTheRestByCodePoint() {
    let before: [(String, String)] = [
      ("2", "10"), ("12", "13"), ("a", "b"), ("a", "ab"), ("1", "a"), ("a1b", "a01c"),
      ("x2y9", "x2y10"), ("aa", "ab"), ("ab", "b"),
    ]
    for (first, second) in before {
      #expect(naturallyBefore(first, second), "\(first) before \(second)")
      #expect(!naturallyBefore(second, first), "\(second) after \(first)")
    }
    #expect(!naturallyBefore("01", "1") && !naturallyBefore("1", "01"))
  }
}

/// A struct holding a class.
struct Wrapping {
  var inner: Account
}

/// An enum holding a class.
enum Wrapped {
  case held(Account)
}
