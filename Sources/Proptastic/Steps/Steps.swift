/// Steps to take on a state, each try on a new one from `start` (decision 32): `steps { Purse() }`,
/// then `.step`, `.when` and `.invariant`, and `forAll(…).check()` to run them.
///
/// ```swift
/// let purse = steps { Purse() }
///   .step("pay", integers(Int64.self).atLeast(1).atMost(100)) { purse, cents in
///     purse.cents += cents
///   }
///   .step("spend", integers(Int64.self).atLeast(1).atMost(100)) { purse, cents in
///     purse.cents -= cents
///   }
///   .when { purse in purse.cents >= 100 }
///   .invariant("never in debt") { purse in purse.cents >= 0 }
/// await forAll(purse).check()
/// ```
///
/// A try draws its run ahead of taking it: for each step a flag saying one more, the step's pick,
/// then its arguments, at most 50 steps, so each step is a span of the choices and shrinking
/// deletes steps and simplifies arguments as it would anything else. A step whose precondition
/// doesn't hold, or that rejects its arguments with `assume`, is skipped, its choices still read.
/// The first invariant to break, or step to fail, ends the run.
public func steps<S>(_ start: @escaping () -> S) -> Steps<S> {
  Steps(start: start)
}

/// A stateful test's steps, their preconditions and its invariants, made by `steps(…)` and run by
/// `forAll(steps).check()`.
public struct Steps<S> {
  let start: () -> S
  var kinds: [Kind<S>] = []
  var invariants: [Invariant<S>] = []
  /// Why the steps can't run, the first mistake said: reported when the property runs.
  var refusal: String?

  /// The step named `name`, its arguments drawn from `arguments`, a domain each, and taken by
  /// `take`: what each of `.step`'s arities adds, as Swift infers a closure's `inout` state only
  /// where the arguments' types are spelled out one by one.
  func adding<each D: IntoDomain>(
    _ name: String, _ arguments: repeat each D,
    take: @escaping (inout S, repeat (each D).Value) throws -> Void
  ) -> Self {
    adding(StepName(name), repeat each arguments, take: take)
  }

  /// The step `name` names, as `adding` adds a step named by its name: what a step builder's
  /// steps add, pinned as its pin functions.
  func adding<each D: IntoDomain>(
    _ name: StepName, _ arguments: repeat each D,
    take: @escaping (inout S, repeat (each D).Value) throws -> Void
  ) -> Self {
    var steps = self
    if kinds.contains(where: { kind in kind.name == name.name }) {
      steps.refuse(
        "there's a step called \(Escaping.quoted(name.name)) already: a pin names a step by its "
          + "name")
    }
    steps.kinds.append(Kind(name, index: kinds.count, repeat each arguments, take: take))
    return steps
  }

  /// The step before this is taken only when `holds` says the state allows it; otherwise the run
  /// skips it, its arguments still drawn, and goes on.
  public func when(_ holds: @escaping (S) -> Bool) -> Self {
    var steps = self
    guard !kinds.isEmpty else {
      steps.refuse(".when(…) is the precondition of the step before it: put it after a .step(…)")
      return steps
    }
    steps.kinds[kinds.count - 1].when = holds
    return steps
  }

  /// What holds at the start and after every step, whatever ran: `.invariant("money is
  /// conserved") { accounts in … }`. A failure names it, and the step after which it broke.
  public func invariant(_ name: String, _ holds: @escaping (S) -> Bool) -> Self {
    var steps = self
    steps.invariants.append(Invariant(name: name, holds: holds))
    return steps
  }

  /// Keeps `mistake` as why the steps can't run, unless one was said before it.
  private mutating func refuse(_ mistake: String) {
    refusal = refusal ?? "proptastic: " + mistake
  }

  /// Why the steps can't run: a mistake made building them, or no step to take.
  var refused: String? {
    refusal ?? (kinds.isEmpty ? "proptastic: steps(…) needs at least one .step(…) to take" : nil)
  }
}

/// A named invariant.
struct Invariant<S> {
  let name: String
  let holds: (S) -> Bool
}

/// A step as `.step` gave it: its name, how it draws its arguments and how a pin gives them, the
/// types it takes, and its precondition.
struct Kind<S> {
  let name: String
  let draw: (Source) -> DrawnStep<S>
  let pinned: ([Any]) -> DrawnStep<S>?
  /// The types of its arguments, as a pin that gives others is told: `(String, Int64)`.
  let takes: String
  var when: ((S) -> Bool)?

  /// The step at `index`, named and pinned as `name` says, that draws its arguments from
  /// `arguments`, each in a span of its own, and takes them as `take` does.
  init<each D: IntoDomain>(
    _ name: StepName, index: Int, _ arguments: repeat each D,
    take: @escaping (inout S, repeat (each D).Value) throws -> Void
  ) {
    let made = { (values: (repeat (each D).Value)) in
      var parts: [Any] = []
      repeat parts.append(each values)
      return DrawnStep<S>(kind: index, said: name.said(parts)) { state in
        try take(&state, repeat each values)
      }
    }
    var types: [String] = []
    repeat types.append(String(describing: (each D).Value.self))
    self.name = name.name
    takes = "(" + types.joined(separator: ", ") + ")"
    draw = { source in made((repeat source.draw(each arguments, in: .argument))) }
    pinned = { given in values(given, repeat (each D).Value.self).map(made) }
  }

  /// Whether the step's precondition holds of `state`, as it does with none.
  func allows(_ state: S) -> Bool {
    when?(state) ?? true
  }
}

/// A named step as a failure shows it, `deposit("alice", 1)`, and pins it, `step("deposit",
/// "alice", 1 as Int64)`.
func said(_ name: String, _ arguments: [Any]) -> Said {
  let source = Writer().all(arguments).map { sources in
    Spelled.items(open: "step(", items: [.text(Escaping.quoted(name))] + sources, close: ")")
  }
  return Said(shown: shownStep(name, arguments), source: source)
}

/// A named step as a failure shows it, however it's pinned: `deposit("alice", 1)`.
func shownStep(_ name: String, _ arguments: [Any]) -> Spelled {
  .items(open: name + "(", items: arguments.map(shown), close: ")")
}

/// `given`, a pin's arguments, as values of `types`, one each; nil when there are more or fewer,
/// or one is of another type.
func values<each V>(_ given: [Any], _ types: repeat (each V).Type) -> (repeat each V)? {
  let cursor = Cursor(given)
  do {
    let values = try (repeat cursor.next(each types))
    return cursor.done ? values : nil
  } catch {
    return nil
  }
}

/// A pin's arguments, read one at a time as the types a step takes.
private final class Cursor {
  private var rest: ArraySlice<Any>

  init(_ given: [Any]) {
    rest = ArraySlice(given)
  }

  /// Whether every argument was read.
  var done: Bool { rest.isEmpty }

  /// The next argument, as a `T`; it throws when there's none, or it's of another type.
  func next<T>(_: T.Type) throws -> T {
    guard let first = rest.first, let value = first as? T else { throw Mismatched() }
    rest = rest.dropFirst()
    return value
  }
}

/// A pin's argument that isn't of the type its step takes.
private struct Mismatched: Error {}
