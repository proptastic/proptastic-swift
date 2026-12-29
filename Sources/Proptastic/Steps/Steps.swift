/// Steps to take on a state, each try on a new one from `start`: `steps { Purse() }`, then `.step`,
/// `.when` and `.invariant`, and `forAll(…).check()` to run them.
///
/// ```swift
/// struct Purse { var cents: Int64 = 0 }
///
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

/// Steps as records: each step one value drawn from `steps`, such as an enum's cases with their
/// payloads, taken by `take` on the state: `steps(Accounts.init, operations()) { accounts,
/// operation in operation.apply(to: &accounts) }`. A failure shows each step as its value, and its
/// pin replays them: `.example(Operation.deposit(to: "alice", amount: 1 as Int64), …)`. A
/// precondition is the record's own: skip the step with `try assume(…)` in `take`.
public func steps<S, D: IntoDomain>(
  _ start: @escaping () -> S, _ steps: D, take: @escaping (inout S, D.Value) throws -> Void
) -> Steps<S> {
  var records = Steps(start: start).adding(StepName(records: "step"), steps, take: take)
  records.records = true
  records.kinds[0].cases = cases(of: steps)
  return records
}

/// A stateful test's steps, their preconditions and its invariants, made by `steps(…)` and run by
/// `forAll(steps).check()`.
public struct Steps<S> {
  private(set) var start: () -> S
  var kinds: [Kind<S>] = []
  var invariants: [Invariant<S>] = []
  /// What checks each step taken, as a spec the steps follow does.
  var watching: Watching<S>?
  /// What a run's last state is told to, for `.inEveryState { … }`.
  var ending: ((S, [TakenStep]) -> Void)?
  /// What a run that a search over every state follows is told to after each step it draws: its
  /// state, its source, and where the step's choices are from.
  var stepping: ((S, Source, Int) -> Void)?
  /// Why the steps can't run, the first mistake said: reported when the property runs.
  var refusal: String?
  /// Whether they're records, `steps(start, domain, take)`'s, each step shown and pinned as itself.
  var records = false

  /// The step named `name`, its arguments drawn from `arguments`, an `Argument` each, and taken by
  /// `take`: what each of `.step`'s arities adds, as Swift infers a closure's `inout` state only
  /// where the arguments' types are spelled out one by one.
  func adding<each A: Argument>(
    _ name: String, _ arguments: repeat each A,
    take: @escaping (inout S, repeat (each A).Value) throws -> Void
  ) -> Self {
    adding(StepName(name), repeat each arguments, take: take)
  }

  /// The step `name` names, as `adding` adds a step named by its name: what a step builder's
  /// steps add, pinned as its pin functions.
  func adding<each A: Argument>(
    _ name: StepName, _ arguments: repeat each A,
    take: @escaping (inout S, repeat (each A).Value) throws -> Void
  ) -> Self {
    adding(Kind(name, index: kinds.count, repeat each arguments, take: take))
  }

  /// The step named `name`, as `adding` adds one, taken by `awaiting`, which may suspend: what
  /// each of `.step`'s arities for a step that awaits adds.
  func adding<each A: Argument>(
    _ name: String, _ arguments: repeat each A,
    awaiting: @escaping (inout S, repeat (each A).Value) async throws -> Void
  ) -> Self {
    adding(StepName(name), repeat each arguments, awaiting: awaiting)
  }

  /// The step `name` names, as `adding` adds a step that awaits named by its name: what a step
  /// builder's steps that await add, pinned as its pin functions.
  func adding<each A: Argument>(
    _ name: StepName, _ arguments: repeat each A,
    awaiting: @escaping (inout S, repeat (each A).Value) async throws -> Void
  ) -> Self {
    adding(Kind(name, index: kinds.count, repeat each arguments, awaiting: awaiting))
  }

  /// `kind`, the next step, refused when another has its name.
  private func adding(_ kind: Kind<S>) -> Self {
    var steps = self
    if kinds.contains(where: { other in other.name == kind.name }) {
      steps.refuse(
        "there's a step called \(Escaping.quoted(kind.name)) already: a pin names a step by its "
          + "name")
    }
    if let refusal = kind.refusal { steps.refuse(refusal) }
    steps.kinds.append(kind)
    return steps
  }

  /// These steps, on the state `model` gives in place of the one they were written for.
  func on(_ model: @escaping () -> S) -> Self {
    var steps = self
    steps.start = model
    return steps
  }

  /// Whether a step draws from what the run has done, handles or the state, so a try's steps are
  /// drawn as the run takes them (decisions 105, 106 and 167).
  var asItGoes: Bool { kinds.contains { kind in kind.asItGoes } }

  /// The step at `index` drawn where its precondition didn't hold: no arguments drawn, and
  /// skipped wherever it's taken.
  func skipped(_ index: Int) -> DrawnStep<S> {
    let name = kinds[index].name
    return DrawnStep(
      kind: index, said: said(name, []), taking: .returns { _ in throw Discarded.error }, name: name
    )
  }

  /// Whether a step awaits, so steps on threads are played on tasks (S13).
  var awaits: Bool { kinds.contains { kind in kind.awaits } }

  /// The step before this is taken only when `holds` says the state allows it; otherwise the run
  /// skips it, its arguments still drawn, and goes on. Where the steps draw as the run goes, as
  /// they do when one draws handles or from the state, it's checked once the step is picked, and a
  /// step it skips draws no arguments, so an argument's domain can rely on it.
  ///
  /// ```swift
  /// struct Stack { var items: [Int] = [] }
  ///
  /// let stack = steps { Stack() }
  ///   .step("push", integers(Int.self)) { stack, item in stack.items.append(item) }
  ///   .step("pop") { stack in stack.items.removeLast() }
  ///   .when { stack in !stack.items.isEmpty }
  /// await forAll(stack).check()
  /// ```
  public func when(_ holds: @escaping (S) -> Bool) -> Self {
    var steps = self
    guard !records else {
      steps.refuse("a record step's precondition is the record's own: skip it in the step")
      return steps
    }
    guard !kinds.isEmpty else {
      steps.refuse(".when(…) is the precondition of the step before it: put it after a .step(…)")
      return steps
    }
    steps.kinds[kinds.count - 1].when = holds
    return steps
  }

  /// What holds at the start and after every step, whatever ran: `.invariant("money is
  /// conserved") { accounts in … }`. A failure names it, and the step after which it broke.
  ///
  /// ```swift
  /// struct Accounts { var balances = [50, 50] }
  ///
  /// let transfers = steps { Accounts() }
  ///   .step("move", integers(Int.self).atLeast(0).atMost(10)) { accounts, amount in
  ///     accounts.balances[0] -= amount
  ///     accounts.balances[1] += amount
  ///   }
  ///   .invariant("money is conserved") { accounts in accounts.balances.reduce(0, +) == 100 }
  /// await forAll(transfers).check()
  /// ```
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
/// types it takes, its precondition, and whether it draws from what the run has done.
struct Kind<S> {
  let name: String
  let draw: (Source, StepDrawing<S>?) -> DrawnStep<S>
  let pinned: ([Any]) -> DrawnStep<S>?
  /// The types of its arguments, as a pin that gives others is told: `(String, Int64)`.
  let takes: String
  let asItGoes: Bool
  /// Why it can't be taken: a mistake in an argument, the first said.
  let refusal: String?
  /// Whether it awaits.
  let awaits: Bool
  var when: ((S) -> Bool)?
  /// How many steps it counts as for the tries: 1, or the cases steps given as values pick between.
  var cases = 1

  /// The step drawn from `source`, its value, where the steps are given as values, one of the cases
  /// the run keeps.
  func drawn(from source: Source, _ drawing: StepDrawing<S>?) -> DrawnStep<S> {
    source.drawingStep(cases: cases) { draw(source, drawing) }
  }

  /// The step at `index`, named and pinned as `name` says, that draws its arguments from
  /// `arguments`, each in a span of its own, and takes them as `take` does, each handle among them
  /// its value.
  init<each A: Argument>(
    _ name: StepName, index: Int, _ arguments: repeat each A,
    take: @escaping (inout S, repeat (each A).Value) throws -> Void
  ) {
    let drawers = (repeat (each arguments).drawer(on: S.self))
    var parts: [Parts] = []
    repeat parts.append(Parts(each drawers))
    self.init(name, parts, awaits: false) { drawn in
      DrawnStep<S>(
        kind: index, said: name.said(drawn),
        taking: .returns { state in
          let cursor = Cursor(drawn)
          try take(&state, repeat try cursor.next(each drawers))
        }, name: name.name, arguments: drawn)
    }
  }

  /// The step at `index`, as the step that returns is, that takes its arguments as `awaiting`
  /// does, which may suspend.
  init<each A: Argument>(
    _ name: StepName, index: Int, _ arguments: repeat each A,
    awaiting: @escaping (inout S, repeat (each A).Value) async throws -> Void
  ) {
    let drawers = (repeat (each arguments).drawer(on: S.self))
    var parts: [Parts] = []
    repeat parts.append(Parts(each drawers))
    self.init(name, parts, awaits: true) { drawn in
      DrawnStep<S>(
        kind: index, said: name.said(drawn),
        taking: .awaits { state in
          let cursor = Cursor(drawn)
          try await awaiting(&state, repeat try cursor.next(each drawers))
        }, name: name.name, arguments: drawn)
    }
  }

  /// The step named `name`, whose arguments' drawers say `parts`, made by `made` from its drawn
  /// or pinned arguments.
  private init(
    _ name: StepName, _ parts: [Parts], awaits: Bool, made: @escaping ([Any]) -> DrawnStep<S>
  ) {
    self.name = name.name
    self.awaits = awaits
    // Closures, not key paths: a key path into a type nested in this generic one doesn't demangle
    // at run time (Swift 6.2).
    takes = "(" + parts.map { part in part.takes }.joined(separator: ", ") + ")"
    asItGoes = parts.contains { part in part.asItGoes }
    refusal = parts.lazy.compactMap { part in part.refusal }.first
    let settled = parts.allSatisfy { part in part.settled }
    draw = { source, drawing in
      let drawn = made(parts.map { part in part.draw(source, drawing) })
      return settled ? drawn : drawn.written
    }
    pinned = { given in
      guard given.count == parts.count,
        zip(parts, given).allSatisfy({ part, argument in part.gives(argument) })
      else {
        return nil
      }
      return made(given).written
    }
  }

  /// Whether the step's precondition holds of `state`, as it does with none.
  func allows(_ state: S) -> Bool {
    when?(state) ?? true
  }

  /// What a step's arguments' drawers say of each one, whatever its type.
  private struct Parts {
    let takes: String
    let asItGoes: Bool
    let refusal: String?
    /// Whether no step can change what a value of it says.
    let settled: Bool
    let gives: (Any) -> Bool
    let drawing: (Source, StepDrawing<S>?) -> Any

    init<Value>(_ drawer: ArgumentDrawer<S, Value>) {
      takes = drawer.takes
      asItGoes = drawer.asItGoes
      refusal = drawer.refusal
      settled = isSettled(Value.self)
      gives = drawer.gives
      drawing = drawer.draw
    }

    /// One draw, in a span of its own.
    func draw(_ source: Source, _ drawing: StepDrawing<S>?) -> Any {
      let span = source.open(.argument)
      defer { source.close(span) }
      return self.drawing(source, drawing)
    }
  }
}

/// A named step as a failure shows it, `deposit("alice", 1)`, and pins it, `step("deposit",
/// "alice", 1 as Int64)`.
func said(_ name: String, _ arguments: [Any]) -> Said {
  let source = Writer().all(arguments).map { sources in
    Spelled.items(open: "step(", items: [.text(Escaping.quoted(name))] + sources, close: ")")
  }
  return Said(
    shown: shownStep(name, arguments), source: source, raw: shownStep(name, arguments, raw: true))
}

/// A named step as a failure shows it, however it's pinned: `deposit("alice", 1)`; or, `raw`, as
/// an event lists it, its whole numbers in decimal.
func shownStep(_ name: String, _ arguments: [Any], raw: Bool = false) -> Spelled {
  .items(
    open: name + "(", items: arguments.map { argument in shown(argument, raw: raw) }, close: ")")
}

/// A step's drawn arguments, each taken in turn as the value its drawer resolves.
private final class Cursor {
  private var rest: ArraySlice<Any>

  init(_ drawn: [Any]) {
    rest = ArraySlice(drawn)
  }

  /// The next argument, as `drawer` resolves it: it throws `NotLive` for a handle that isn't.
  func next<S, Value>(_ drawer: ArgumentDrawer<S, Value>) throws -> Value {
    defer { rest = rest.dropFirst() }
    return try drawer.resolve(rest.first as Any)
  }
}
