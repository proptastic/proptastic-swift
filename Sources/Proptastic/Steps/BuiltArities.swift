// `.step` on steps `@StepBuilder` made, `BankingSteps`, each of `Steps`' arities, returning the
// built steps, so a hand-written step goes between typed ones as in Java, where the generated
// class extends `Steps`. One `Argument` per argument, each of its own type: the fluent
// vocabulary's typed arities, the exception to the four parameters (AGENTS.md, 16).

extension BuiltSteps {

  /// A hand-written step with nothing to draw, as `Steps`' `.step` adds it, between the typed ones.
  public func step(
    _ name: String,
    take: @escaping (inout State) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, take: take))
  }

  /// A hand-written step of one argument, as ``Steps``' `.step` adds it, between the typed ones.
  public func step<A: Argument>(
    _ name: String, _ first: A,
    take: @escaping (inout State, A.Value) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, take: take))
  }

  /// A hand-written step of two arguments, as ``Steps``' `.step` adds it, between the typed ones.
  public func step<A: Argument, B: Argument>(
    _ name: String, _ first: A, _ second: B,
    take: @escaping (inout State, A.Value, B.Value) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step of three arguments, as ``Steps``' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C,
    take: @escaping (inout State, A.Value, B.Value, C.Value) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step of four arguments, as ``Steps``' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D,
    take: @escaping (inout State, A.Value, B.Value, C.Value, D.Value) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, fourth, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step of five arguments, as ``Steps``' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E,
    take: @escaping (inout State, A.Value, B.Value, C.Value, D.Value, E.Value) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, fourth, fifth, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step of six arguments, as ``Steps``' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument, F: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E, _ sixth: F,
    take:
      @escaping (inout State, A.Value, B.Value, C.Value, D.Value, E.Value, F.Value) throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, fourth, fifth, sixth, take: take))
  }

  /// A hand-written step that awaits with nothing to draw, as `Steps`' `.step` adds it, between the typed ones.
  public func step(
    _ name: String,
    take: @escaping (inout State) async throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, take: take))
  }

  /// A hand-written step that awaits of one argument, as `Steps`' `.step` adds it, between the typed ones.
  public func step<A: Argument>(
    _ name: String, _ first: A,
    take: @escaping (inout State, A.Value) async throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, take: take))
  }

  /// A hand-written step that awaits of two arguments, as `Steps`' `.step` adds it, between the typed ones.
  public func step<A: Argument, B: Argument>(
    _ name: String, _ first: A, _ second: B,
    take: @escaping (inout State, A.Value, B.Value) async throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step that awaits of three arguments, as `Steps`' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C,
    take: @escaping (inout State, A.Value, B.Value, C.Value) async throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step that awaits of four arguments, as `Steps`' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D,
    take: @escaping (inout State, A.Value, B.Value, C.Value, D.Value) async throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, fourth, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step that awaits of five arguments, as `Steps`' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E,
    take: @escaping (inout State, A.Value, B.Value, C.Value, D.Value, E.Value) async throws -> Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, fourth, fifth, take: take))
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A hand-written step that awaits of six arguments, as `Steps`' `.step` adds it, between the typed ones.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument, F: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E, _ sixth: F,
    take:
      @escaping (inout State, A.Value, B.Value, C.Value, D.Value, E.Value, F.Value) async throws ->
      Void
  ) -> Self {
    Self(steps: steps.step(name, first, second, third, fourth, fifth, sixth, take: take))
  }

}
