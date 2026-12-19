/// `false` and `true`, each as likely, `false` the simpler.
///
/// ```swift
/// await forAll(booleans(), booleans()).check { left, right in
///   #expect((left && right) == !(!left || !right))
/// }
/// ```
public func booleans() -> Booleans {
  Booleans()
}

/// Booleans: made by `booleans()`.
public struct Booleans: Domain {
  /// `false` from a choice of 0, `true` from 1.
  public func draw(_ source: Source) -> Bool {
    source.flag(0.5)
  }
}
