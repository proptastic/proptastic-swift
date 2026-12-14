import Foundation
import Testing

@testable import Proptastic

/// `value` written as a model's JSON, as a protocol line.
private func line(_ value: any Encodable) throws -> String {
  try ModelJSON.written(value).line
}

private struct Docket: Encodable {
  let held: Int64
  let quantity: UInt32
  let limit: UInt128
  let note: String?
}

private enum Instruction: Encodable {
  case close
  case deposit(amount: Int64)
  case withdraw(UInt8)
  case move(UInt8, UInt8)
  case mixed(UInt8, to: UInt8)
}

private enum Direction: String, Encodable, CodingKeyRepresentable {
  case buy
}

/// A field of every type a container writes by itself.
private struct EveryField: Encodable {
  var flag = true
  var name = "n"
  var double = 0.5
  var float: Float = 0.25
  var int = -1
  var int8: Int8 = -8
  var int16: Int16 = -16
  var int32: Int32 = -32
  var int64: Int64 = -64
  var int128: Int128 = -128
  var uint: UInt = 1
  var uint8: UInt8 = 8
  var uint16: UInt16 = 16
  var uint32: UInt32 = 32
  var uint64: UInt64 = 64
  var uint128: UInt128 = 128
}

/// The fields of `EveryField`, each optional.
private struct EveryOptional: Encodable {
  // An optional `Bool` is what's being written: the container has its own call for one.
  // swiftlint:disable:next discouraged_optional_boolean
  var flag: Bool?
  var name: String?
  var double: Double?
  var float: Float?
  var int: Int?
  var int8: Int8?
  var int16: Int16?
  var int32: Int32?
  var int64: Int64?
  var int128: Int128?
  var uint: UInt?
  var uint8: UInt8?
  var uint16: UInt16?
  var uint32: UInt32?
  var uint64: UInt64?
  var uint128: UInt128?

  /// Each field set to what `EveryField` holds.
  static let set = EveryOptional(
    flag: true, name: "n", double: 0.5, float: 0.25, int: -1, int8: -8, int16: -16, int32: -32,
    int64: -64, int128: -128, uint: 1, uint8: 8, uint16: 16, uint32: 32, uint64: 64, uint128: 128)
}

/// The values of `EveryField`, as an array an `Encodable` writes one at a time.
private struct EveryItem: Encodable {
  func encode(to encoder: any Encoder) throws {
    var items = encoder.unkeyedContainer()
    try items.encode(true)
    try items.encode("n")
    try items.encode(0.5)
    try items.encode(0.25 as Float)
    try items.encode(-1)
    try items.encode(-8 as Int8)
    try items.encode(-16 as Int16)
    try items.encode(-32 as Int32)
    try items.encode(-64 as Int64)
    try items.encode(-128 as Int128)
    try items.encode(1 as UInt)
    try items.encode(8 as UInt8)
    try items.encode(16 as UInt16)
    try items.encode(32 as UInt32)
    try items.encode(64 as UInt64)
    try items.encode(128 as UInt128)
  }
}

/// A value that holds one that can't be written, in each place a value can be held.
private struct Holding: Encodable {
  var field: Unencodable?
  var optional: Unencodable?

  private enum Keys: CodingKey {
    case field, optional
  }

  func encode(to encoder: any Encoder) throws {
    var object = encoder.container(keyedBy: Keys.self)
    if let field { try object.encode(field, forKey: .field) }
    try object.encodeIfPresent(optional, forKey: .optional)
  }
}

/// A value whose `Encodable` writes nothing.
private struct Silent: Encodable {
  func encode(to encoder: any Encoder) throws {}
}

/// An enum whose own `Encodable` writes two members, which no case of `Codable`'s makes.
private enum Both: Encodable {
  case both

  private enum Keys: CodingKey {
    case one, other
  }

  func encode(to encoder: any Encoder) throws {
    var object = encoder.container(keyedBy: Keys.self)
    _ = object.nestedContainer(keyedBy: Keys.self, forKey: .one)
    _ = object.nestedContainer(keyedBy: Keys.self, forKey: .other)
  }
}

/// An optional value no container writes by itself.
private struct HeldSteps: Encodable {
  var steps: [Instruction]?
}

/// A value whose `Encodable` throws.
private struct Unencodable: Encodable {
  struct Refusal: Error, CustomStringConvertible {
    var description: String { "no JSON for this" }
  }

  func encode(to encoder: any Encoder) throws {
    throw Refusal()
  }
}

/// A value written through every kind of container an `Encodable` can ask for.
private struct Nesting: Encodable {
  private enum Keys: String, CodingKey {
    case inner, list, parent, held
  }

  func encode(to encoder: any Encoder) throws {
    #expect(encoder.userInfo.isEmpty)
    var object = encoder.container(keyedBy: Keys.self)
    try object.encode(Direction.buy, forKey: .held)
    var inner = object.nestedContainer(keyedBy: Keys.self, forKey: .inner)
    try inner.encode(1, forKey: .list)
    var list = object.nestedUnkeyedContainer(forKey: .list)
    try list.encode(true)
    var deeper = list.nestedUnkeyedContainer()
    #expect(deeper.codingPath.map(\.stringValue) == ["list", "1"])
    try deeper.encodeNil()
    var keyed = list.nestedContainer(keyedBy: Keys.self)
    try keyed.encodeNil(forKey: .inner)
    var listed = list.superEncoder().singleValueContainer()
    try listed.encode("super")
    #expect(list.count == 4)
    var parent = object.superEncoder(forKey: .parent).singleValueContainer()
    try parent.encode(2)
    var above = object.superEncoder().singleValueContainer()
    try above.encode(3)
  }
}

@Suite struct WritingTests {
  @Test func everyIntegerIsAnExactWholeNumber() throws {
    #expect(try line(-5 as Int8) == "-5")
    #expect(try line(-300 as Int16) == "-300")
    #expect(try line(-70_000 as Int32) == "-70000")
    #expect(try line(Int64.min) == "-9223372036854775808")
    #expect(try line(Int.max) == "9223372036854775807")
    #expect(try line(Int128.min) == "-170141183460469231731687303715884105728")
    #expect(try line(200 as UInt8) == "200")
    #expect(try line(60_000 as UInt16) == "60000")
    #expect(try line(4_000_000_000 as UInt32) == "4000000000")
    #expect(try line(UInt64.max) == "18446744073709551615")
    #expect(try line(UInt.max) == "18446744073709551615")
    #expect(try line(UInt128.max) == "340282366920938463463374607431768211455")
  }

  @Test func floatingPointIsWrittenSoItReadsBackAsFloatingPoint() throws {
    #expect(try line(1.5) == "1.5")
    #expect(try line(1.0) == "1.0")
    #expect(try line(0.5 as Float) == "0.5")
    #expect(try line(0.1 as Float) == "0.10000000149011612")
    #expect(try line(1e300) == "1e300")
    #expect(try line(Double.nan) == "NaN")
    #expect(try line(Double.infinity) == "Infinity")
    #expect(try line(-Double.infinity) == "-Infinity")
    #expect(try ModelJSON.written(0.5 as Float) == .float(0.5))
  }

  @Test func scalarsAreWrittenAsJSONWritesThem() throws {
    #expect(try line(true) == "true")
    #expect(try line(false) == "false")
    #expect(try line("tea") == "\"tea\"")
    #expect(try line(Int?.none) == "null")
    #expect(try line(UInt8?.some(3)) == "3")
  }

  @Test func aStructIsAnObjectOfItsFieldsInOrderAnAbsentOneNull() throws {
    let order = Docket(held: 0, quantity: 1, limit: 1, note: nil)
    #expect(try line(order) == #"{"held":0,"quantity":1,"limit":1,"note":null}"#)
    let noted = Docket(held: 0, quantity: 1, limit: 1, note: "rush")
    #expect(try line(noted) == #"{"held":0,"quantity":1,"limit":1,"note":"rush"}"#)
  }

  @Test func eachContainerWritesEveryTypeItTakesByItself() throws {
    let values = #"true,"n",0.5,0.25,-1,-8,-16,-32,-64,-128,1,8,16,32,64,128"#
    #expect(try line(EveryItem()) == "[\(values)]")
    let names = [
      "flag", "name", "double", "float", "int", "int8", "int16", "int32", "int64", "int128",
      "uint", "uint8", "uint16", "uint32", "uint64", "uint128",
    ]
    let fields = zip(names, values.split(separator: ",")).map { name, value in
      "\"\(name)\":\(value)"
    }
    #expect(try line(EveryField()) == "{\(fields.joined(separator: ","))}")
    #expect(try line(EveryOptional.set) == "{\(fields.joined(separator: ","))}")
    let none = names.map { name in "\"\(name)\":null" }.joined(separator: ",")
    #expect(try line(EveryOptional()) == "{\(none)}")
    #expect(try line(HeldSteps(steps: nil)) == #"{"steps":null}"#)
    #expect(try line(HeldSteps(steps: [.close])) == #"{"steps":["close"]}"#)
  }

  @Test func aCaseIsItsNameOrTaggedWithIt() throws {
    #expect(try line(Instruction.close) == #""close""#)
    #expect(try line(Both.both) == #"{"one":{},"other":{}}"#)
    #expect(try line(Silent()) == "{}")
    #expect(try line(Instruction.deposit(amount: 5)) == #"{"deposit":{"amount":5}}"#)
    #expect(try line(Instruction.withdraw(3)) == #"{"withdraw":3}"#)
    #expect(try line(Instruction.move(1, 2)) == #"{"move":[1,2]}"#)
    #expect(try line(Instruction.mixed(1, to: 2)) == #"{"mixed":{"_0":1,"to":2}}"#)
    #expect(try line(Direction.buy) == #""buy""#)
    #expect(try line([Instruction.close]) == #"["close"]"#)
    #expect(try line(Instruction?.some(.close)) == #""close""#)
  }

  @Test func listsAreArraysInOrder() throws {
    #expect(try line([3, 1, 2]) == "[3,1,2]")
    #expect(try line([UInt8]()) == "[]")
    #expect(try line([[1], []]) == "[[1],[]]")
  }

  @Test func aSetIsASetAndAnyOtherCollectionAnArray() throws {
    #expect(try ModelJSON.written(Set(["alice"])) == .set([.text("alice")]))
    #expect(try ModelJSON.written(["alice"]) == .array([.text("alice")]))
    let desk = ["traders": Set(["bob"])]
    #expect(try ModelJSON.written(desk) == .object([.init("traders", .set([.text("bob")]))]))
    #expect(try ModelJSON.written(Set<Int>?.some([7])) == .set([.whole("7")]))
  }

  @Test func aMapIsAnObjectItsKeysAsStringsInOrder() throws {
    #expect(try line([10: "ten", -2: "minus two"]) == #"{"-2":"minus two","10":"ten"}"#)
    #expect(try line(["open": true]) == #"{"open":true}"#)
    let letters = ["f": 6, "b": 2, "e": 5, "a": 1, "d": 4, "c": 3, "h": 8, "g": 7]
    #expect(try line(letters) == #"{"a":1,"b":2,"c":3,"d":4,"e":5,"f":6,"g":7,"h":8}"#)
    #expect(try line([Direction.buy: 1]) == #"{"buy":1}"#)
    #expect(try line([UInt64.max: 0]) == #"{"18446744073709551615":0}"#)
    #expect(try line([true: 0]) == #"{"true":0}"#)
    #expect(try line([Instruction.close: 0]) == #"{"close":0}"#)
  }

  @Test func aKeyNoEditionWritesTheSameWayIsRefused() {
    let refused = { (key: String) in
      NotWritten(
        reason: "a map's key is written as a string, a number or an enum's name, not \(key)")
    }
    #expect(throws: refused("1.5")) { try ModelJSON.written([1.5: 0]) }
    #expect(throws: refused("[1]")) { try ModelJSON.written([[1]: 0]) }
    #expect(throws: refused(#"{"withdraw":1}"#)) {
      try ModelJSON.written([Instruction.withdraw(1): 0])
    }
  }

  @Test func whatAValuesEncodableThrowsIsWhyItIsntWritten() {
    let why = NotWritten(reason: "no JSON for this")
    #expect(throws: why) { try ModelJSON.written(Unencodable()) }
    #expect(throws: why) { try ModelJSON.written(Holding(field: Unencodable())) }
    #expect(throws: why) { try ModelJSON.written(Holding(optional: Unencodable())) }
    #expect(throws: why) { try ModelJSON.written(Unencodable?.some(Unencodable())) }
    #expect(throws: why) { try ModelJSON.written([Unencodable()]) }
    #expect(throws: why) { try ModelJSON.written(["key": Unencodable()]) }
    #expect(throws: why) { try ModelJSON.written([Unencodable(): 1]) }
  }

  @Test func everyContainerWritesIntoItsPlace() throws {
    let expected =
      #"{"held":"buy","inner":{"list":1},"list":[true,[null],{"inner":null},"super"],"parent":2,"super":3}"#
    #expect(try line(Nesting()) == expected)
    #expect(ItemKey(stringValue: "1") == nil)
    #expect(ItemKey(intValue: 3)?.intValue == 3)
  }
}

extension Unencodable: Hashable {}

extension Instruction: Hashable {}
