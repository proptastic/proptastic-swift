/// How many values a filter draws before it discards the try.
let filterAttempts = 100

extension Domain {
  /// Each value passed through `transform`: `integers(UInt32.self).atMost(9).map { $0 * 2 }`. It
  /// draws as this domain does, so it shrinks as this domain does.
  public func map<Mapped>(_ transform: @escaping (Value) -> Mapped) -> Map<Self, Mapped> {
    Map(domain: self, transform: transform)
  }

  /// Only the values that pass `keep`. A try that can't find one within 100 draws is discarded,
  /// as `assume` discards it, and counts toward giving up.
  public func filter(_ keep: @escaping (Value) -> Bool) -> Filter<Self> {
    Filter(domain: self, keep: keep)
  }

  /// A value from the domain that this one's value picks, for when one value decides another's
  /// domain (decision 7): `integers().atLeast(0).atMost(9).flatMap { n in lists(booleans())
  /// .ofSize(n) }`.
  public func flatMap<Picked: Domain>(_ pick: @escaping (Value) -> Picked) -> FlatMap<Self, Picked>
  {
    FlatMap(domain: self, pick: pick)
  }
}

/// A domain's values passed through a function: made by `map`.
public struct Map<D: Domain, Value>: Domain, Refusing {
  let domain: D
  let transform: (D.Value) -> Value

  var refusal: String? { Proptastic.refusal(of: domain) }

  /// The domain's value, transformed.
  public func draw(_ source: Source) -> Value {
    transform(source.draw(domain))
  }
}

/// A domain's values that pass a test: made by `filter`.
public struct Filter<D: Domain>: Domain, Refusing {
  let domain: D
  let keep: (D.Value) -> Bool

  var refusal: String? { Proptastic.refusal(of: domain) }

  /// The first value drawn that `keep` keeps; the try rejected after 100 that it doesn't.
  public func draw(_ source: Source) -> D.Value {
    var value = source.draw(domain)
    for _ in 1..<filterAttempts where !keep(value) {
      value = source.draw(domain)
    }
    if !keep(value) {
      source.reject(by: "a filter")
    }
    return value
  }
}

/// A value from the domain another value picks: made by `flatMap`.
public struct FlatMap<D: Domain, Picked: Domain>: Domain, Refusing {
  let domain: D
  let pick: (D.Value) -> Picked

  var refusal: String? { Proptastic.refusal(of: domain) }

  /// The first value, then a value of the domain it picks.
  public func draw(_ source: Source) -> Picked.Value {
    source.draw(pick(source.draw(domain)))
  }
}

/// Your own domain: each value drawn from the `Source` the closure is handed, in the order
/// written (decision 6).
///
/// ```swift
/// let trades = domain { source in
///   Trade(
///     symbol: source.draw(elements("AAPL", "MSFT")),
///     quantity: source.draw(integers().atLeast(1).atMost(1_000_000)),
///     buy: source.draw(booleans()))
/// }
/// ```
public func domain<Value>(_ body: @escaping (Source) -> Value) -> Made<Value> {
  Made(body: body)
}

/// Your own domain, combined: a value made from one drawn from each of `domains`, in order, by
/// `make`: `domain(symbols, quantities, into: Trade.init)`, or with a trailing closure,
/// `domain(integers(), integers()) { a, b in (min(a, b), max(a, b)) }`. Swift needs the label
/// after a parameter pack (S1).
public func domain<Value, each D: Domain>(
  _ domains: repeat each D, into make: @escaping (repeat (each D).Value) -> Value
) -> Made<Value> {
  var refusals: [String?] = []
  repeat refusals.append(refusal(of: each domains))
  return Made(body: { source in make(repeat source.draw(each domains)) }, refused: refusals)
}

/// Your own domain: made by `domain(…)`.
public struct Made<Value>: Domain, Refusing {
  let body: (Source) -> Value
  var refused: [String?] = []

  var refusal: String? { refused.lazy.compactMap { $0 }.first }

  /// The closure's value, drawn from `source`.
  public func draw(_ source: Source) -> Value {
    body(source)
  }
}
