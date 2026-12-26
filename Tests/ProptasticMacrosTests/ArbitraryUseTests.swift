import ProptasticMacros
import Testing

@testable import Proptastic

@Arbitrary
enum Side: Equatable {
  case buy, sell
}

@Arbitrary
struct Trade: Equatable {
  let side: Side
  var quantity: UInt32
  /// Given a value of its own, so not drawn.
  let venue = "XLON"
  /// Watched, but stored: drawn.
  var limit: Int8? {
    didSet {}
  }
  /// Computed: not drawn.
  var total: Int { Int(quantity) * 2 }
  /// Static: not drawn.
  static let fee = 1
}

/// A struct with a string field, as the docs' trades have.
@Arbitrary
struct Quote: Equatable {
  let symbol: String
  var cents: UInt8
}

/// A public type, whose conformance is public too.
@Arbitrary
public struct Empty: Equatable {}

@Arbitrary
indirect enum Expression: Equatable {
  case number(UInt8)
  case negated(Expression)
  case sum(_ left: Expression, right: Expression)

  /// How many cases deep its first terms go.
  var depth: Int {
    switch self {
    case .number: 0
    case .negated(let inner), .sum(let inner, _): 1 + inner.depth
    }
  }
}

/// A type nested in another.
enum Shop {
  @Arbitrary
  struct Line: Equatable {
    var quantity: UInt8
  }

  @Arbitrary
  struct Order: Equatable {
    var lines: [Line]
  }
}

/// The value `domain` draws from the choices `text`, and the choices it drew, each with its bound.
func replayed<D: IntoDomain>(_ domain: D, _ text: String) throws -> (
  value: D.Value, choices: String
) {
  let source = Source.replay(try Choices(parsing: text))
  let value = source.draw(domain)
  return (value, source.choices.text)
}

@Suite struct ArbitraryUseTests {
  /// Its own cases, not those of an enum a case or a field holds; a struct is one.
  @Test func anEnumIsAsManyCasesAsItDeclares() {
    #expect(cases(of: any(Side.self)) == 2)
    #expect(cases(of: any(Expression.self)) == 3)
    #expect(cases(of: any(Expression.self).filter { _ in true }) == 3)
    #expect(cases(of: any(Trade.self)) == 1)
    #expect(cases(of: any(UInt8.self)) == 1)
  }

  @Test func anEnumIsOneOfItsCasesTheFirstTheSimplest() throws {
    #expect(try replayed(any(Side.self), "") == (.buy, "0/1"))
    #expect(try replayed(any(Side.self), "1") == (.sell, "1/1"))
  }

  /// `venue` has a value of its own, `total` is computed and `fee` static: none is drawn.
  @Test func aStructDrawsEachStoredFieldInOrder() throws {
    let trade = try replayed(any(Trade.self), "1 5 1 3")
    #expect(trade.value == Trade(side: .sell, quantity: 5, limit: 2))
    #expect(trade.choices == "1/1 5/4294967295 1/1 3/255")
  }

  @Test func withGivesAFieldItsOwnDomainByKeyPath() throws {
    let trades = any(Trade.self).with(\Trade.quantity, integers(UInt32.self).atLeast(1).atMost(9))
    #expect(try replayed(trades, "0 4 0").value == Trade(side: .buy, quantity: 5, limit: nil))
    let orders = any(Shop.Order.self).with(\Shop.Line.quantity, elements(7))
    let order = try replayed(orders, "1 0 0")
    #expect(order == (Shop.Order(lines: [Shop.Line(quantity: 7)]), "1/1 0/0 0/1"))
  }

  @Test func aKeyPathThatIsntAFieldDrawnIsRefused() {
    #expect(
      Proptastic.refusal(of: any(Trade.self).with(\Trade.total, elements(4)))
        == "proptastic: any(Trade.self).with(…) names a field of Trade, of type Int, that Trade "
        + "doesn't draw by type.")
    #expect(
      Proptastic.refusal(of: any(Trade.self).with(\Trade.limit, elements(Int8(4) as Int8?))) == nil)
  }

  @Test func aStringFieldIsDrawnByItsTypeAndTakesADomainOfItsOwn() throws {
    #expect(try replayed(any(Quote.self), "1 7 0 2").value == Quote(symbol: "h", cents: 2))
    let quotes = any(Quote.self).with(\Quote.symbol, elements("ACME"))
    #expect(try replayed(quotes, "0 3").value == Quote(symbol: "ACME", cents: 3))
  }

  @Test func anEmptyStructIsItsOneValueFromNoChoices() throws {
    #expect(try replayed(any(Empty.self), "") == (Empty(), ""))
  }

  @Test func anEnumsCasesDrawTheirValuesByTypeWithTheirLabels() throws {
    let sum = try replayed(any(Expression.self), "2 0 3 1 0 4")
    #expect(sum.value == .sum(.number(3), right: .negated(.number(4))))
    #expect(sum.choices == "2/2 0/2 3/255 1/2 0/2 4/255")
  }

  @Test func anEnumThatHoldsItselfEndsPastFourLevels() throws {
    let deep = try replayed(any(Expression.self), "1 1 1 1 1 1 1 9")
    #expect(deep.value.depth == 4)
    #expect(deep.choices == "1/2 1/2 1/2 1/2 0/0 1/255")
  }
}
