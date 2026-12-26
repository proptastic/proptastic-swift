/// How many values a filter draws before it discards the try.
let filterAttempts = 100

extension Domain {
  /// Each value passed through `transform`: `integers(UInt32.self).atMost(9).map { $0 * 2 }`. It
  /// draws as this domain does, so it shrinks as this domain does.
  ///
  /// ```swift
  /// let evens = integers(UInt32.self).atMost(9).map { digit in digit * 2 }
  /// await forAll(evens).check { even in #expect(even % 2 == 0) }
  /// ```
  public func map<Mapped>(_ transform: @escaping (Value) -> Mapped) -> Map<Self, Mapped> {
    Map(domain: self, transform: transform)
  }

  /// Only the values that pass `keep`. A try that can't find one within 100 draws is discarded,
  /// as `assume` discards it, and counts toward giving up.
  ///
  /// ```swift
  /// let odds = integers(Int.self).filter { number in number % 2 != 0 }
  /// await forAll(odds).check { odd in #expect(odd % 2 != 0) }
  /// ```
  public func filter(_ keep: @escaping (Value) -> Bool) -> Filter<Self> {
    Filter(domain: self, keep: keep)
  }

  /// A value from the domain that this one's value picks, for when one value decides another's
  /// domain: `integers().atLeast(0).atMost(9).flatMap { n in lists(booleans()).ofSize(n) }`.
  ///
  /// ```swift
  /// let ranges = integers(Int.self).atLeast(1).atMost(9).flatMap { most in
  ///   integers(Int.self).atLeast(0).atMost(most).map { least in least...most }
  /// }
  /// await forAll(ranges).check { range in #expect(!range.isEmpty) }
  /// ```
  public func flatMap<Picked: IntoDomain>(_ pick: @escaping (Value) -> Picked) -> FlatMap<
    Self, Picked
  > {
    FlatMap(domain: self, pick: pick)
  }
}

/// How often `.edges(…)` draws one of its values: one try in this many.
let edgesOneIn: UInt64 = 8

extension Domain {
  /// This domain, with `values` drawn as well, one try in 8: edge values of your own, such as
  /// `integers().atLeast(1).atMost(3000).edges(1900, 2000, 2100)` for a leap-year rule. The other
  /// tries draw from this domain as before.
  ///
  /// ```swift
  /// let gregorian = Calendar(identifier: .gregorian)
  /// let years = integers(Int.self).atLeast(1600).atMost(3000).edges(1900, 2000, 2100)
  /// await forAll(years).check { year in
  ///   let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  ///   let february = gregorian.date(from: DateComponents(year: year, month: 2))
  ///   let days = february.flatMap { gregorian.range(of: .day, in: .month, for: $0)?.count }
  ///   #expect(days == (leap ? 29 : 28))
  /// }
  /// ```
  public func edges(_ first: Value, _ rest: Value...) -> Edges<Self> {
    Edges(domain: self, values: [first] + rest, same: nil)
  }
}

extension Domain where Value: Equatable {
  /// `.edges(…)`, which, its values told apart by `==`, shrinks an edge as the domain's plain value
  /// it is, and a plain value that is an edge among the edges too.
  public func edges(_ first: Value, _ rest: Value...) -> Edges<Self> {
    Edges(domain: self, values: [first] + rest, same: ==)
  }
}

extension Domain where Value: Equatable {
  /// This domain without `values`, told apart by `==`: a value the domain can't draw is no matter.
  /// `integers()` and `elements(…)` step over the values by their index, so none is ever drawn; any
  /// other domain rejects one as `filter` does, and giving up counts it.
  ///
  /// ```swift
  /// await forAll(integers(Int.self).excluding(0)).check { divisor in
  ///   #expect(divisor.signum() != 0)
  /// }
  /// ```
  public func excluding(_ values: Value...) -> Excluding<Self> {
    Excluding(domain: self, left: values)
  }
}

/// A domain with edge values of your own: made by `.edges(…)`. It draws as
/// `oneOf(weighted(7, domain), elements(values))` draws, a part, then its value.
public struct Edges<D: Domain>: Domain, Refusing, Labelled {
  let domain: D
  let values: [D.Value]
  /// How two values are told apart, where they can be: what says an edge's plain form.
  let same: ((D.Value, D.Value) -> Bool)?

  var refusal: String? { Proptastic.refusal(of: domain) }

  var name: String? { Proptastic.name(of: domain) }

  /// A part, then its value: the domain seven picks in eight, else one of the edges. Where values
  /// can be told apart, an edge says the choices the domain draws it from plainly, and a plain
  /// value that is an edge says its edge's, so a counterexample shrinks to the smallest value
  /// that fails, among the edges first.
  public func draw(_ source: Source) -> D.Value {
    let mark = source.mark
    let last = edgesOneIn - 1
    if source.even(last) < last {
      let value = source.draw(domain)
      if let same, let at = values.firstIndex(where: { edge in same(edge, value) }) {
        let edge = source.checked(self, draws: value, from: [last, UInt64(at)], same: same)
        source.asEdge(from: mark, edge)
      }
      return value
    }
    let value = values[Int(source.even(UInt64(values.count - 1)))]
    if let same {
      let plain = source.checked(self, draws: value, from: plainChoices(of: value), same: same)
      source.plainly(from: mark, plain)
    }
    return value
  }
}

extension Edges: PlainChoosing {
  /// The domain's part, then its choices for `value`.
  func plainChoices(of value: D.Value) -> [UInt64]? {
    Proptastic.plainChoices(of: domain, value).map { plain in [0] + plain }
  }
}

/// A domain's values but those left out: made by `.excluding(…)` on a domain that doesn't draw by
/// index. A value drawn that's left out is rejected, as a filter rejects one.
public struct Excluding<D: Domain>: Domain, Refusing, Labelled where D.Value: Equatable {
  let domain: D
  let left: [D.Value]

  var refusal: String? { Proptastic.refusal(of: domain) }

  var name: String? { Proptastic.name(of: domain) }

  /// As a filter draws, a value left out rejected.
  public func draw(_ source: Source) -> D.Value {
    filtered(source, domain, by: "`.excluding(…)`") { value in !left.contains(value) }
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
    filtered(source, domain, by: "a filter", keep)
  }
}

/// The first value of `domain` that `keep` keeps, within 100 draws; the try rejected after 100
/// that it doesn't, `by` saying what rejected it.
func filtered<D: Domain>(
  _ source: Source, _ domain: D, by: String, _ keep: (D.Value) -> Bool
) -> D.Value {
  let filter = source.open(.filter)
  defer { source.close(filter) }
  var value = source.draw(domain, in: .attempt)
  var attempts = 1
  while !kept(value, keep, source), attempts < filterAttempts {
    value = source.draw(domain, in: .attempt)
    attempts += 1
  }
  if !keep(value) {
    source.reject(by: by)
  }
  return value
}

/// Whether `keep` keeps `value`, which a filter drew: counted in `source` for the `filter` health
/// check.
private func kept<Value>(_ value: Value, _ keep: (Value) -> Bool, _ source: Source) -> Bool {
  let kept = keep(value)
  source.filtered.drew += 1
  source.filtered.rejected += kept ? 0 : 1
  return kept
}

/// A value from the domain another value picks: made by `flatMap`.
public struct FlatMap<D: Domain, Picked: IntoDomain>: Domain, Refusing {
  let domain: D
  let pick: (D.Value) -> Picked

  var refusal: String? { Proptastic.refusal(of: domain) }

  /// The first value, then a value of the domain it picks.
  public func draw(_ source: Source) -> Picked.Value {
    source.draw(pick(source.draw(domain)))
  }
}

/// Your own domain: each value drawn from the ``Source`` the closure is handed, in the order
/// written.
///
/// ```swift
/// struct Trade {
///   let symbol: String
///   let quantity: Int
///   let buy: Bool
/// }
///
/// let trades = domain { source in
///   Trade(
///     symbol: source.draw(elements("AAPL", "MSFT")),
///     quantity: source.draw(integers().atLeast(1).atMost(1_000_000)),
///     buy: source.draw(booleans()))
/// }
/// await forAll(trades).check { trade in #expect(trade.quantity >= 1) }
/// ```
public func domain<Value>(_ body: @escaping (Source) -> Value) -> Made<Value> {
  Made(body: body)
}

/// Your own domain, combined: a value made from one drawn from each of `domains`, in order, by
/// `make`: `domain(symbols, quantities, into: Trade.init)`, or with a trailing closure,
/// `domain(integers(), integers()) { a, b in (min(a, b), max(a, b)) }`. Swift needs the label after
/// a parameter pack.
public func domain<Value, each D: IntoDomain>(
  _ domains: repeat each D, into make: @escaping (repeat (each D).Value) -> Value
) -> Made<Value> {
  var refusals: [String?] = []
  repeat refusals.append(refusal(of: each domains))
  let body = { (source: Source) in
    let record = source.open(.record)
    defer { source.close(record) }
    return make(repeat source.draw(each domains, in: .field))
  }
  return Made(body: body, refused: refusals)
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

/// Its domain's cases.
extension Edges: Casing {
  var cases: Int { Proptastic.cases(of: domain) }
}

/// Its domain's cases.
extension Excluding: Casing {
  var cases: Int { Proptastic.cases(of: domain) }
}

/// Its domain's cases.
extension Filter: Casing {
  var cases: Int { Proptastic.cases(of: domain) }
}
