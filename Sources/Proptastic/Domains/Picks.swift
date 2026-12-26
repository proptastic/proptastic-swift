/// One of `values`, each as likely, so a value given twice is drawn twice as often; the first the
/// simplest: `elements("buy", "sell", "hold")`.
///
/// ```swift
/// await forAll(elements("buy", "sell", "hold")).check { side in
///   #expect(["buy", "sell", "hold"].contains(side))
/// }
/// ```
public func elements<T>(_ first: T, _ rest: T...) -> Elements<T> {
  Elements(values: [first] + rest, refusal: nil)
}

/// One of `values`, each as likely, the first the simplest: `elements(Side.allCases)`. With none,
/// its property fails saying so; drawn inside a domain of your own, which can't say first, it
/// traps.
public func elements<C: Collection>(_ values: C) -> Elements<C.Element> {
  let refusal = values.isEmpty ? "proptastic: elements(…) needs at least one value" : nil
  return Elements(values: Array(values), refusal: refusal)
}

/// One of the values given: made by `elements(…)`.
public struct Elements<T>: Domain, Refusing {
  let values: [T]
  let refusal: String?

  /// The value at the index a choice picks, each index as likely at random.
  public func draw(_ source: Source) -> T {
    values[Int(source.even(UInt64(values.count - 1)))]
  }
}

/// The enum's cases among its values, a value of another type being one.
extension Elements: Casing {
  var cases: Int { Set(values.map(caseName)).count }
}

/// The name of the enum's case `value` is; empty where it isn't an enum's.
private func caseName(_ value: Any) -> String {
  let mirror = Mirror(reflecting: value)
  guard mirror.displayStyle == .enum else { return "" }
  return mirror.children.first?.label ?? "\(value)"
}

extension Elements where T: Equatable {
  /// These values without `values`, every copy of each, so none is drawn and a shrink never lands
  /// on one: `elements("buy", "sell", "hold").excluding("hold")`. With none left, its property
  /// fails saying so.
  public func excluding(_ left: T...) -> Self {
    let rest = values.filter { value in !left.contains(value) }
    let none = rest.isEmpty ? "proptastic: elements(…).excluding(…) leaves no value to draw" : nil
    return Elements(values: rest.isEmpty ? values : rest, refusal: refusal ?? none)
  }
}

/// A value from one of `domains`, each as likely unless `weighted`; the first the simplest:
/// `oneOf(deposits, withdrawals)`.
///
/// ```swift
/// let credits = integers(Int.self).atLeast(1).atMost(100)
/// let debits = integers(Int.self).atLeast(-100).atMost(-1)
/// await forAll(oneOf(credits, debits)).check { amount in #expect(amount != 0) }
/// ```
public func oneOf<Value>(_ domains: any IntoDomain<Value>...) -> OneOf<Value> {
  OneOf(parts: domains.map(OneOf.Part.init))
}

/// A value from one of several domains: made by `oneOf(…)`.
public struct OneOf<Value>: Domain, Refusing {
  /// A part: how much it weighs, how it draws, and why it has no values, if it can say.
  struct Part {
    let weight: UInt64
    let draw: (Source) -> Value
    let refusal: String?
    let cases: Int

    init(_ part: any IntoDomain<Value>) {
      let domain = part.asDomain
      weight = (domain as? any Weighing)?.weight ?? 1
      draw = { source in source.draw(domain) }
      refusal = Proptastic.refusal(of: domain)
      cases = Proptastic.cases(of: domain)
    }
  }

  let parts: [Part]

  var refusal: String? {
    parts.lazy.compactMap(\.refusal).first
  }

  /// A value from the part a pick up to the total weight falls in, by each part's weight.
  public func draw(_ source: Source) -> Value {
    let variant = source.open(.variant)
    defer { source.close(variant) }
    var pick = source.even(parts.reduce(0) { total, part in total + part.weight } - 1)
    var at = 0
    while pick >= parts[at].weight {
      pick -= parts[at].weight
      at += 1
    }
    return parts[at].draw(source)
  }
}

/// Its parts' cases, added up.
extension OneOf: Casing {
  var cases: Int { parts.reduce(0) { total, part in total + part.cases } }
}

/// `domain`, weighing `weight` in a `oneOf`: `oneOf(weighted(3, elements(Side.buy)),
/// elements(Side.sell))` draws `.buy` three times in four. A domain without a weight weighs 1. The
/// first part is still the simplest, what a counterexample shrinks to.
///
/// ```swift
/// enum Side { case buy, sell }
///
/// let sides = oneOf(weighted(3, elements(Side.buy)), elements(Side.sell))
/// await forAll(sides).check { side in #expect(side == .buy || side == .sell) }
/// ```
public func weighted<D: IntoDomain>(_ weight: Int, _ domain: D) -> Weighted<D.AsDomain> {
  let refusal =
    weight < 1 ? "proptastic: weighted(…) needs a weight of 1 or more, not \(weight)" : nil
  return Weighted(weight: UInt64(Swift.max(weight, 1)), domain: domain.asDomain, refused: refusal)
}

/// A domain with a weight in a `oneOf`: made by `weighted(…)`.
public struct Weighted<D: Domain>: Domain, Refusing, Weighing {
  let weight: UInt64
  let domain: D
  let refused: String?

  var refusal: String? { refused ?? Proptastic.refusal(of: domain) }

  /// Its domain's value.
  public func draw(_ source: Source) -> D.Value {
    source.draw(domain)
  }
}

/// A domain that weighs other than 1 in a `oneOf`.
protocol Weighing {
  var weight: UInt64 { get }
}

/// Its domain's cases.
extension Weighted: Casing {
  var cases: Int { Proptastic.cases(of: domain) }
}
