/// The source of what a `@StepBuilder` protocol gets beside it: `BankingSteps`, its steps, a typed
/// method for each; and `BankingStep`, a pin function for each.
struct StepSources {
  let steps: StepProtocol
  /// The steps type's generic state, named as none of the protocol's names.
  let state: String

  /// The sources of the protocol `steps`.
  init(_ steps: StepProtocol) {
    self.steps = steps
    state = unused("S", in: steps.words)
  }

  /// `struct BankingSteps<S: Banking>: Proptastic.BuiltSteps`, with the doc comment above it.
  var stepsHead: String {
    let name = steps.name
    return """
      /// The steps of `\(name)`, a typed method for each, made by `@StepBuilder`: start them with
      /// `\(name)Steps.steps { … }`, and run them with `forAll(…)`.
      \(steps.access)struct \(name)Steps<\(state): \(name)>: Proptastic.BuiltSteps
      """
  }

  /// `BankingSteps`'s members: the steps, what holds them, how a run of them starts, a typed method for each step,
  /// and `.when` and `.invariant` returning it, so its steps follow them.
  var stepsMembers: [String] {
    let access = steps.access
    let start = [
      "/// The steps the typed methods added.",
      "\(access)let steps: Proptastic.Steps<\(state)>",
    ]
    let holding = [
      "/// Steps holding `steps`, as each typed method and a hand-written `.step` return them.",
      "\(access)init(steps: Proptastic.Steps<\(state)>) {",
      "  self.steps = steps",
      "}",
    ]
    let starting = [
      "/// Steps on a state from `start`, each try on a new one.",
      "\(access)static func steps(_ start: @escaping () -> \(state)) -> Self {",
      "  Self(steps: Proptastic.steps(start))",
      "}",
    ]
    let when = [
      "/// The step before this is taken only when `holds` says the state allows it.",
      "\(access)func when(_ holds: @escaping (\(state)) -> Bool) -> Self {",
      "  Self(steps: self.steps.when(holds))",
      "}",
    ]
    let invariant = [
      "/// What holds at the start and after every step, whatever ran.",
      "\(access)func invariant(_ name: String, _ holds: @escaping (\(state)) -> Bool) -> Self {",
      "  Self(steps: self.steps.invariant(name, holds))",
      "}",
    ]
    let made = [start, holding, starting] + steps.steps.map(typedStep) + [when, invariant]
    return made.map { lines in lines.joined(separator: "\n") }
  }

  /// `deposit(to: D1, amount: D2)`: the step, each argument drawn from its domain, or from the
  /// handles `@Handle` lists it among, calling the protocol's method on the state.
  func typedStep(_ step: StepMethod) -> [String] {
    let drawn = step.arguments.filter { argument in argument.handle == nil }
    let domains = drawn.indices.map { place in unused("D\(place + 1)", in: steps.words) }
    let generics = domains.map { domain in "\(domain): Proptastic.Argument" }
    let wheres = zip(domains, drawn).map { domain, argument in
      "\(domain).Value == \(argument.type)"
    }
    let declared = zip(domains, drawn).map { domain, argument in declaration(argument, domain) }
    let binding = unused("state", in: step.arguments.map(\.name))
    let taken =
      ["\(binding): inout \(state)"]
      + step.arguments.map { argument in "\(argument.name): \(argument.type)" }
    let pin = "\(steps.name)Step.\(compound(step))"
    let built = ["\"\(step.name)\"", "pinnedAs: \"\(pin)\""] + step.arguments.map(handed)
    return [
      "/// The step `\(steps.name).\(compound(step))`, each argument drawn from its domain or its handles.",
      "\(steps.access)func \(step.name)\(angled(generics))(\(declared.joined(separator: ", ")))"
        + " -> Self\(wheres.isEmpty ? "" : " where " + wheres.joined(separator: ", ")) {",
      "  Self(steps: self.steps.built(\(built.joined(separator: ", "))\(step.awaiting ? ", awaiting:" : ")") {",
      "    (\(taken.joined(separator: ", "))) in \(call(step, on: binding))",
      "  }\(step.awaiting ? ")" : ""))",
      "}",
    ]
  }

  /// `enum BankingStep`, with the doc comment above it.
  var pinsHead: String {
    let name = steps.name
    return """
      /// One step of `\(name)`, pinned, made by `@StepBuilder`: for `.example(…)`, as a failure's
      /// `pin it:` line writes it.
      \(steps.access)enum \(name)Step
      """
  }

  /// `BankingStep`'s members: a function for each step that pins it.
  var pinsMembers: [String] {
    steps.steps.map(pinFunction) + references
  }

  /// The function that pins `step`, a handle drawn as its reference, `BankingStep.account(1)`.
  func pinFunction(_ step: StepMethod) -> String {
    let declared = step.arguments.map { argument in
      declaration(argument, argument.handle == nil ? argument.type : "Proptastic.KeptHandle")
    }
    let given = ["\"\(step.name)\""] + step.arguments.map(\.name)
    return [
      "/// The step `\(steps.name).\(compound(step))`, pinned.",
      "\(steps.access)static func \(step.name)(\(declared.joined(separator: ", ")))"
        + " -> Proptastic.Step {",
      "  Proptastic.step(\(given.joined(separator: ", ")))",
      "}",
    ].joined(separator: "\n")
  }

  /// A reference for each name of handles, `account(1)`, in the order of their names.
  var references: [String] {
    Set(steps.steps.flatMap(\.handles).map(\.name)).sorted().map { name in
      [
        "/// The `number`th of the handles \"\(name)\" the run kept, from 1, as a pin names it.",
        "\(steps.access)static func \(name)(_ number: Int) -> Proptastic.KeptHandle {",
        "  Proptastic.handle(\"\(name)\", number)",
        "}",
      ].joined(separator: "\n")
    }
  }
}

/// `to: String`, `_ amount: String`, or `from account: String`: `argument` declared as of `type`.
func declaration(_ argument: StepArgument, _ type: String) -> String {
  switch argument.label {
  case argument.name: "\(argument.name): \(type)"
  case let label?: "\(label) \(argument.name): \(type)"
  case nil: "_ \(argument.name): \(type)"
  }
}

/// `deposit(to:amount:)`: the step's compound name.
func compound(_ step: StepMethod) -> String {
  step.name + "(" + step.arguments.map { argument in (argument.label ?? "_") + ":" }.joined() + ")"
}

/// `try state.deposit(to: to, amount: amount)`: the protocol's method called on `binding`, awaited
/// when it's `async`, what it returns dropped.
func call(_ step: StepMethod, on binding: String) -> String {
  let given = step.arguments.map { argument in
    argument.label.map { label in "\(label): \(argument.name)" } ?? argument.name
  }
  let called = "\(binding).\(step.name)(\(given.joined(separator: ", ")))"
  let tried = (step.throwing ? "try " : "") + (step.awaiting ? "await " : "")
  guard step.returned != nil else { return tried + called }
  guard let kept = step.keeps else { return "_ = " + tried + called }
  return tried + "Proptastic.handles(\"\(kept.name)\", of: \(kept.type).self).keep(\(called))"
}

/// How the typed method gives `argument` to the step: its domain, or the handles it's drawn from.
func handed(_ argument: StepArgument) -> String {
  guard let handle = argument.handle else { return argument.name }
  return "Proptastic.handles(\"\(handle.name)\", of: \(argument.type).self)"
}

/// `<D1: Proptastic.IntoDomain, …>`, or nothing for no generics.
func angled(_ generics: [String]) -> String {
  generics.isEmpty ? "" : "<" + generics.joined(separator: ", ") + ">"
}

/// `base`, or `base` and an underscore or more, whichever first is none of `taken`.
func unused(_ base: String, in taken: some Sequence<String>) -> String {
  let taken = Set(taken)
  var name = base
  while taken.contains(name) { name += "_" }
  return name
}

extension StepProtocol {
  /// The protocol's name, and every word its steps' arguments are named and typed with: what the
  /// generated code's own names mustn't shadow.
  var words: [String] {
    [name]
      + steps.flatMap(\.arguments).flatMap { argument in
        [argument.name]
          + argument.type.split { character in
            !(character.isLetter || character.isNumber || character == "_")
          }.map(String.init)
      }
  }
}
