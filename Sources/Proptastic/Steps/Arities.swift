// Each of `.step`'s arities: a closure's `inout` state is inferred only where the arguments'
// types are spelled out one by one, not through a parameter pack of any other length than one
// (Swift 6.2 and 6.3), so each number of arguments, none to six as Java's, is a method of its own.
// Each takes one `Argument` per argument, each of its own type, which a pack or variadics would lose:
// the fluent vocabulary's typed arities, the exception to the four parameters (AGENTS.md, 16).

extension Steps {
  /// A step named `name` with nothing to draw, taken by `take` on the state: `.step("clear") {
  /// purse in … }`. A step that records an issue fails, `step 3 failed: clear()`; one that throws,
  /// `step 3 threw: clear()`; one that skips itself with `try assume(…)` before it changes
  /// anything is skipped.
  public func step(_ name: String, take: @escaping (inout S) throws -> Void) -> Self {
    adding(name, take: take)
  }

  /// A step named `name`, its argument drawn from `first`, and taken by `take` on the state:
  /// `.step("pay", cents()) { purse, cents in … }`. The argument is an `Argument`: a domain, the
  /// `Handles` earlier steps kept, or `fromState { … }`. A step that records an issue fails, `step
  /// 3 failed: pay(1)`; one that throws, `step 3 threw: pay(1)`; one that rejects its argument
  /// with `try assume(…)` before it changes anything, or whose handle isn't live, is skipped.
  ///
  /// ```swift
  /// struct Purse { var cents = 0 }
  ///
  /// let purse = steps { Purse() }
  ///   .step("pay", integers(Int.self).atLeast(1).atMost(100)) { purse, cents in
  ///     purse.cents += cents
  ///   }
  ///   .invariant("never negative") { purse in purse.cents >= 0 }
  /// await forAll(purse).check()
  /// ```
  public func step<A: Argument>(
    _ name: String, _ first: A, take: @escaping (inout S, A.Value) throws -> Void
  ) -> Self {
    adding(name, first, take: take)
  }

  /// A step of two arguments, as the step of one: `.step("deposit", people(), amounts()) {
  /// accounts, person, amount in … }`.
  public func step<A: Argument, B: Argument>(
    _ name: String, _ first: A, _ second: B,
    take: @escaping (inout S, A.Value, B.Value) throws -> Void
  ) -> Self {
    adding(name, first, second, take: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step of three arguments, as the step of one.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C,
    take: @escaping (inout S, A.Value, B.Value, C.Value) throws -> Void
  ) -> Self {
    adding(name, first, second, third, take: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step of four arguments, as the step of one.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D,
    take: @escaping (inout S, A.Value, B.Value, C.Value, D.Value) throws -> Void
  ) -> Self {
    adding(name, first, second, third, fourth, take: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step of five arguments, as the step of one.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E,
    take: @escaping (inout S, A.Value, B.Value, C.Value, D.Value, E.Value) throws -> Void
  ) -> Self {
    adding(name, first, second, third, fourth, fifth, take: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step of six arguments, as the step of one.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument, F: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E, _ sixth: F,
    take: @escaping (inout S, A.Value, B.Value, C.Value, D.Value, E.Value, F.Value) throws -> Void
  ) -> Self {
    adding(name, first, second, third, fourth, fifth, sixth, take: take)
  }
}
