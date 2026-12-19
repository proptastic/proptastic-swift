/// Skips this try unless `condition` holds: the try is discarded, and doesn't count toward the
/// tries. Swift can leave a closure only by throwing, so it's `try assume(…)` (S2).
///
/// ```swift
/// await forAll(integers(Int.self), integers(Int.self)).check { dividend, divisor in
///   try assume(divisor > 0)
///   #expect(dividend % divisor == dividend - dividend / divisor * divisor)
/// }
/// ```
public func assume(_ condition: Bool) throws {
  if !condition { throw Discarded() }
}

/// A try that `assume` discarded.
struct Discarded: Error {}
