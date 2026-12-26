extension Domain {
  /// This domain, its draw named `label` wherever a failure names a draw: the counterexample line,
  /// `amount = 100`, and the block comment before its value in the pin line, `.example(/* amount */
  /// 100, /* note */ "")`, when there are several draws. A closure's parameter names can't be read
  /// at run time, so a draw has a name only when it's given one.
  ///
  /// A label is for output only: a pin passes values by place, so it needn't be a Swift name. It
  /// draws as this domain does, from the same choices, so no seed, id, corpus entry or shrink
  /// changes. Say it last: `.edges(…)`, `.excluding(…)` and `.writtenAs(…)` keep the name, but a
  /// domain made from this one by `map`, `filter` or `flatMap` draws something else and has none.
  ///
  /// Its property fails saying why if `label` is empty, holds `*/`, which would end the pin's
  /// comment, or `/*`, which would open another, as Swift's block comments nest, or breaks a line.
  /// A character a value's text escapes, as a bidi control, is shown escaped, `\u{202e}`.
  ///
  /// ```swift
  /// let amounts = integers(UInt32.self).atMost(1_000).named("amount in cents")
  /// await forAll(amounts, strings().named("note")).check { amount, _ in
  ///   #expect(amount <= 1_000)
  /// }
  /// ```
  public func named(_ label: String) -> Named<Self> {
    Named(domain: self, label: label)
  }
}

/// A domain that names its draw for a failure, as `.named(…)` does, or keeps the name of the domain
/// it's made from.
protocol Labelled {
  /// The draw's name as a failure shows it; nil when it has none.
  var name: String? { get }
}

/// The name `domain` gives its draw; nil when it gives none.
func name(of domain: some IntoDomain) -> String? {
  (domain.asDomain as? any Labelled)?.name
}

/// A domain whose draw a failure names: made by `.named(…)`. It draws as its domain does, from the
/// same choices and in the same spans.
public struct Named<D: Domain>: Domain, Refusing, Labelled {
  let domain: D
  let label: String

  var refusal: String? { labelRefusal(label) ?? Proptastic.refusal(of: domain) }

  var name: String? { Escaping.visible(label) }

  /// The domain's value.
  public func draw(_ source: Source) -> D.Value {
    domain.draw(source)
  }
}

extension Named: PlainChoosing {
  /// The domain's choices for `value`.
  func plainChoices(of value: D.Value) -> [UInt64]? {
    Proptastic.plainChoices(of: domain, value)
  }
}

/// Why `label` can't name a draw; nil when it can. It can't be empty; hold `*/`, which would end
/// the comment a pin names it in, or `/*`, which would open another, as Swift's block comments
/// nest; or break a line, which a one-line fact can't hold.
func labelRefusal(_ label: String) -> String? {
  if label.isEmpty { return "proptastic: a draw's name can't be empty: give .named(…) a label" }
  for (pair, does) in [("*/", "end"), ("/*", "open")] where label.contains(pair) {
    return "proptastic: a draw's name can't hold \(pair), which would \(does) a comment in the pin "
      + "line: \(Escaping.visible(label))"
  }
  let breaks: Set<Unicode.Scalar> = ["\n", "\r", "\u{85}", "\u{2028}", "\u{2029}"]
  if label.unicodeScalars.contains(where: breaks.contains) {
    return "proptastic: a draw's name is one line: \(Escaping.quoted(label))"
  }
  return nil
}

/// Its domain's cases.
extension Named: Casing {
  var cases: Int { Proptastic.cases(of: domain) }
}
