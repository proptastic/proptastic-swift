/// A type `any(T.self)` can draw: each value from the choices a ``Source`` hands out, laid out as
/// proptastic's own domains lay theirs, so a smaller choice draws a simpler value. Every integer
/// and floating-point type, `Bool`, `Character`, `String`, `Optional`, `Array`, `Set` and
/// `Dictionary` is one, and a struct or an enum of yours with `@Arbitrary`, from
/// `ProptasticMacros`.
///
/// A type of your own `@Arbitrary` can't read is drawn by hand, from the ``Source``:
///
/// ```swift
/// struct Cents: Arbitrary {
///   let value: UInt64
///
///   static func arbitrary(from source: Source, byType: ByType) -> Cents {
///     Cents(value: source.draw(integers(UInt64.self).atMost(1_000_000)))
///   }
/// }
///
/// await forAll(any(Cents.self)).check { cents in #expect(cents.value <= 1_000_000) }
/// ```
public protocol Arbitrary {
  /// One value, from the choices `source` hands out. `byType` draws a part by its type,
  /// `byType.draw(UInt32.self, from: source)`, and a field by its key path,
  /// `byType.field(\Line.quantity, from: source)`, so a `.with` reaches it.
  static func arbitrary(from source: Source, byType: ByType) -> Self

  /// Adds the types a value holds, `parts.holds([Line].self)`, and the fields it draws,
  /// `parts.holds(\Line.quantity)`: so a `.with` knows its field is drawn, and a type that holds
  /// itself knows how deep it is. A type that holds nothing drawn by type adds nothing.
  static func holds(_ parts: inout Parts)
}

extension Arbitrary {
  /// Nothing: a type that holds no part drawn by type.
  public static func holds(_ parts: inout Parts) {}
}

/// Every value of `type` by its type, as its ``Arbitrary`` says: `any(UInt8.self)`,
/// `any([Set<Int32>].self)`, `any(Trade.self)`.
///
/// ```swift
/// await forAll(any([Int32].self)).check { numbers in
///   #expect(numbers.sorted().count == numbers.count)
/// }
/// ```
public func any<T: Arbitrary>(_ type: T.Type) -> Arbitraries<T> {
  Arbitraries(given: [:], refusal: nil)
}

/// Values of a type by its type: made by `any(…)`.
public struct Arbitraries<T: Arbitrary>: Domain, Refusing {
  /// The domain each field given its own is drawn from, by its key path: each a `(Source) -> F`.
  let given: [AnyKeyPath: Any]
  /// Why the domain has no values, said where it's checked; nil when it has some.
  let refusal: String?

  /// A value of `T`, its fields drawn by type unless given a domain of their own.
  public func draw(_ source: Source) -> T {
    ByType(given: given, from: source).draw(T.self, from: source)
  }

  /// This domain with `field` drawn from `domain`, wherever its type is drawn, however deep:
  /// `any(Order.self).with(\Line.quantity, integers(UInt32.self).atLeast(1).atMost(9))` reaches
  /// every `Line` of every `Order`. The key path is typed by the struct and the field, so a field
  /// renamed or retyped breaks at compile time. A key path `T` never draws, a field of a type it
  /// doesn't hold or one that isn't a field drawn by type, is refused when its property runs.
  ///
  /// ```swift
  /// struct Line: Arbitrary {
  ///   let quantity: UInt32
  ///
  ///   static func arbitrary(from source: Source, byType: ByType) -> Line {
  ///     Line(quantity: byType.field(\Line.quantity, from: source))
  ///   }
  ///
  ///   static func holds(_ parts: inout Parts) {
  ///     parts.holds(\Line.quantity)
  ///   }
  /// }
  ///
  /// let lines = any(Line.self).with(\Line.quantity, integers(UInt32.self).atLeast(1).atMost(9))
  /// await forAll(lines).check { line in #expect((1...9).contains(line.quantity)) }
  /// ```
  public func with<S: Arbitrary, F, D: IntoDomain>(_ field: KeyPath<S, F>, _ domain: D) -> Self
  where D.Value == F {
    var given = given
    let drawn = domain.asDomain
    given[field] = { (source: Source) in source.draw(drawn) }
    let said = refusal ?? never(field) ?? Proptastic.refusal(of: drawn)
    return Arbitraries(given: given, refusal: said)
  }

  /// Why `field` is never drawn in a value of `T`; nil when it's a field `T` draws.
  private func never<S: Arbitrary, F>(_ field: KeyPath<S, F>) -> String? {
    var parts = Parts()
    parts.holds(T.self)
    if parts.fields.contains(field) {
      return nil
    }
    let written = "proptastic: any(\(T.self).self).with(…) names a field of \(S.self)"
    guard parts.reached(S.self) else {
      return "\(written) that's never drawn, because \(T.self) holds no \(S.self)."
    }
    return "\(written), of type \(F.self), that \(S.self) doesn't draw by type."
  }
}

/// An `@Arbitrary` enum's cases; any other type is one.
extension Arbitraries: Casing {
  var cases: Int {
    var parts = Parts()
    T.holds(&parts)
    return parts.ownCases
  }
}
