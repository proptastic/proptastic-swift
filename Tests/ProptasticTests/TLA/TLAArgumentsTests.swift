import Foundation
import Testing

@testable import Proptastic

/// Whether the spec's value `spec`, TLC's text, is the step's argument `argument`.
private func matches(_ spec: String, _ argument: Any) throws -> Bool {
  guard let plain = TLA.plain(argument) else { return false }
  return TLA.isArgument(try TLA.read(spec), plain)
}

/// An order, a step's argument of no plain kind's.
private struct SpecPlaced {
  let quantity: Int
}

/// Orders, an enum.
private enum SpecName {
  case alpha, beta
  case held(Int)
}

/// A side of a trade, an enum written as a string.
private enum SpecSide: String, Encodable {
  case buy = "BUY"
}

/// A value whose `Encodable` refuses to write it.
private struct SpecRefusing: Encodable {
  func encode(to encoder: any Encoder) throws { throw NotWritten(reason: "no") }
}

/// A ticket, a value of the test's own that says its TLA+ value.
private struct SpecTicket: TLAValue {
  var tla: String { "<<1, A>>" }
}

@Suite struct TLAArgumentsTests {
  @Test func aStepsArgumentIsTheSpecsOnlyOfItsOwnKind() throws {
    #expect(try !matches(#""1""#, 1))
    #expect(try !matches(#""true""#, true))
    #expect(try !matches("1", 1.0))
    #expect(try !matches("1", "1"))
    #expect(try !matches("TRUE", "TRUE"))
    #expect(try !matches("A", Character("A")))
    #expect(try !matches("A", SpecName.held(1)))
    #expect(try !matches("<<1, 2>>", [2, 1]))
    #expect(try !matches("{1, 2}", [1, 2]))
    #expect(try !matches("<<1, 2>>", Set([1, 2])))
    #expect(try !matches("[q |-> 1]", SpecPlaced(quantity: 1)))
    #expect(try !matches("<<1>>", [1.0]))
    #expect(try !matches("{1}", Set([1.5])))
    #expect(TLA.plain(SpecName.held(1)) == nil)
    #expect(TLA.plain([1.0]) == nil)
    #expect(TLA.plain(["A": SpecRefusing()]) == nil)
  }

  @Test func aStepsArgumentOfTheSpecsOwnKindIsIt() throws {
    #expect(try matches("A", "A"))
    #expect(try matches("alpha", SpecName.alpha))
    #expect(try !matches("alpha", SpecName.beta))
    #expect(try matches(#""A""#, "A"))
    #expect(try matches("1", 1 as UInt8))
    #expect(try matches("-2", -2 as Int32))
    #expect(try !matches("2", 3 as UInt64))
    #expect(try matches("TRUE", true))
    #expect(try !matches("TRUE", false))
    #expect(try matches("<<1, 2>>", [1, 2]))
    #expect(try !matches("<<1, 2>>", [1]))
    #expect(try !matches("<<1, 2>>", [1, 3]))
    #expect(try matches("<<>>", [Int]()))
    #expect(try matches("BUY", SpecSide.buy))
    #expect(try matches("<<1, A>>", SpecTicket()))
    #expect(try matches("(A :> <<1>> @@ B :> <<>>)", ["B": [Int](), "A": [1]]))
    // TLC prints an empty function as it prints an empty sequence.
    #expect(try matches("<<>>", [String: Int]()))
    #expect(try !matches("<<1>>", [String: Int]()))
    #expect(try !matches("<<>>", ["A": 1]))
    #expect(try !matches("(A :> 1)", ["A": 2]))
    #expect(try !matches("(A :> 1)", ["B": 1]))
    #expect(try !matches("(A :> 1)", ["A": 1, "B": 1]))
    #expect(try !matches("(A :> 1 @@ B :> 3)", ["A": 1, "B": 2]))
  }

  @Test func aSetArgumentIsASetOfTheSameMembersInAnyOrder() throws {
    #expect(try matches("{1, 2}", Set([2, 1])))
    #expect(try !matches("{1, 2}", Set([1])))
    #expect(try !matches("{1}", Set([1, 2])))
    #expect(try !matches("{1, 3}", Set([1, 2])))
    #expect(try matches("{<<1>>}", Set([[1]])))
  }
}
