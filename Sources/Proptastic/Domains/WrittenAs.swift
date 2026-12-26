extension Domain {
  /// This domain, its values written on a failure's pin line as `form` says, for a type proptastic
  /// can't write itself: `moneys.writtenAs { money in "Money(cents: \(money.cents))" }`, so the pin
  /// is `.example(Money(cents: 1))` rather than the seed, and a list, set, dictionary, optional,
  /// tuple or struct holding it pins too. The counterexample line shows the value as before.
  ///
  /// It draws exactly as this domain does, so no seed, id, corpus entry or shrink changes. The
  /// form is asked only when a pin line is written, never on a passing try, and one that throws
  /// leaves the value with no source form. A value keeps its form wherever it ends up, in a
  /// collection or a struct another domain builds, or returned unchanged by `map`, found by its
  /// type and how it's shown; `map` can't know how to write a value it makes anew, so that value
  /// has none unless its own domain says, `.map(transform).writtenAs(…)`.
  ///
  /// ```swift
  /// struct Money: Equatable { let cents: Int }
  ///
  /// let moneys = integers(Int.self).atLeast(0).atMost(10_000).map { cents in Money(cents: cents) }
  ///   .writtenAs { money in "Money(cents: \(money.cents))" }
  /// await forAll(moneys).check { money in #expect(money.cents >= 0) }
  /// ```
  public func writtenAs(_ form: @escaping (Value) throws -> String) -> WrittenAs<Self> {
    WrittenAs(domain: self, form: form)
  }
}

/// A domain whose values a pin line writes as a form of your own: made by `.writtenAs(…)`.
public struct WrittenAs<D: Domain>: Domain, Refusing, Labelled {
  let domain: D
  let form: (D.Value) throws -> String

  var refusal: String? { Proptastic.refusal(of: domain) }

  var name: String? { Proptastic.name(of: domain) }

  /// The domain's value, noted with its form while a pin line is written.
  public func draw(_ source: Source) -> D.Value {
    let value = domain.draw(source)
    source.note(value, form)
    return value
  }
}

extension WrittenAs: PlainChoosing {
  /// The domain's choices for `value`.
  func plainChoices(of value: D.Value) -> [UInt64]? {
    Proptastic.plainChoices(of: domain, value)
  }
}

extension Source {
  /// Notes `value` as `form` writes it, while a pin line is written; a `form` that throws leaves
  /// it with no source.
  func note<Value>(_ value: Value, _ form: (Value) throws -> String) {
    guard noting else { return }
    let boxed: Any = value
    let source = try? form(value)
    notes.append(
      Note(kind: ObjectIdentifier(type(of: boxed)), shown: shown(boxed).flat, source: source))
  }
}

/// Its domain's cases.
extension WrittenAs: Casing {
  var cases: Int { Proptastic.cases(of: domain) }
}
