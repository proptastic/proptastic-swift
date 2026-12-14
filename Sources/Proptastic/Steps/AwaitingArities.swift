// Each of `.step`'s arities for a step that awaits, as Arities.swift's for one that returns: a
// closure that awaits takes these, one that doesn't the others, Swift preferring a closure that
// doesn't suspend where it can. One `Argument` per argument, each of its own type: the fluent
// vocabulary's typed arities, the exception to the four parameters (AGENTS.md, 16).

extension Steps {
  /// A step named `name` with nothing to draw, which awaits: `.step("refresh") { cache in await
  /// cache.refresh() }`. Taken one at a time, it runs on a thread of proptastic's own while the
  /// run waits for it. On threads, each thread's steps run in a task of their own, and every
  /// suspension of a step, of its `async let`s and task groups' children, and of the default
  /// actors it calls is a point (S13); a `Task { … }`, a detached task, the main actor and an actor
  /// with an executor of its own run outside the schedule, and a sleep comes back by a timer,
  /// which a schedule may not replay. Every thread's task runs on one thread of proptastic's, so
  /// `Thread.current` is the same in each, and a lock isn't a point there: wait with `await`.
  public func step(_ name: String, take: @escaping (inout S) async throws -> Void) -> Self {
    adding(name, awaiting: take)
  }

  /// A step that awaits, its argument drawn from `first`, as the step of none that awaits.
  public func step<A: Argument>(
    _ name: String, _ first: A, take: @escaping (inout S, A.Value) async throws -> Void
  ) -> Self {
    adding(name, first, awaiting: take)
  }

  /// A step that awaits, of two arguments, as the step of none that awaits.
  public func step<A: Argument, B: Argument>(
    _ name: String, _ first: A, _ second: B,
    take: @escaping (inout S, A.Value, B.Value) async throws -> Void
  ) -> Self {
    adding(name, first, second, awaiting: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step that awaits, of three arguments, as the step of none that awaits.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C,
    take: @escaping (inout S, A.Value, B.Value, C.Value) async throws -> Void
  ) -> Self {
    adding(name, first, second, third, awaiting: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step that awaits, of four arguments, as the step of none that awaits.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D,
    take: @escaping (inout S, A.Value, B.Value, C.Value, D.Value) async throws -> Void
  ) -> Self {
    adding(name, first, second, third, fourth, awaiting: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step that awaits, of five arguments, as the step of none that awaits.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E,
    take: @escaping (inout S, A.Value, B.Value, C.Value, D.Value, E.Value) async throws -> Void
  ) -> Self {
    adding(name, first, second, third, fourth, fifth, awaiting: take)
  }

  // One domain per argument, each its own type: the typed arities' exception (AGENTS.md, 16).
  /// A step that awaits, of six arguments, as the step of none that awaits.
  public func step<  // swiftlint:disable:this function_parameter_count
    A: Argument, B: Argument, C: Argument, D: Argument, E: Argument, F: Argument
  >(
    _ name: String, _ first: A, _ second: B, _ third: C, _ fourth: D, _ fifth: E, _ sixth: F,
    take:
      @escaping (inout S, A.Value, B.Value, C.Value, D.Value, E.Value, F.Value) async throws
      -> Void
  ) -> Self {
    adding(name, first, second, third, fourth, fifth, sixth, awaiting: take)
  }
}
