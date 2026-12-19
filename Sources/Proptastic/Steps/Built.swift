/// Steps `@StepBuilder` made, `BankingSteps`: a typed method per step of a protocol, and the
/// steps they add, which `forAll(…)` runs (decision 38, the `stepBuilder` binding, E12).
@_documentation(visibility: internal)
public protocol BuiltSteps {
  /// The state the steps are taken on.
  associatedtype State

  /// The steps the typed methods added, with their preconditions and invariants.
  var steps: Steps<State> { get }

  /// Built steps holding `steps`, as each typed method and hand-written `.step` returns them.
  init(steps: Steps<State>)
}

/// Starts a stateful test of steps `@StepBuilder` made: `forAll(BankingSteps.steps { Bank() }
/// .deposit(to: people(), amount: amounts()))`, then `.check()`, as `forAll(steps)` does.
public func forAll<Built: BuiltSteps>(
  _ built: Built, fileID: String = #fileID, filePath: String = #filePath, line: Int = #line
) -> StatefulProperty<Built.State> {
  forAll(built.steps, fileID: fileID, filePath: filePath, line: line)
}

extension Steps {
  /// The step `name`, its arguments drawn from `arguments`, an `Argument` each, taken by `take`, and
  /// pinned as a call of `pin`, the compound name of the pin function `@StepBuilder` made for it,
  /// `BankingStep.deposit(to:amount:)`: what each of a step builder's typed methods adds. Made for
  /// the macro's expansions, so it may change in any release.
  @_documentation(visibility: internal)
  public func built<each A: Argument>(
    _ name: String, pinnedAs pin: String, _ arguments: repeat each A,
    take: @escaping (inout S, repeat (each A).Value) throws -> Void
  ) -> Self {
    adding(StepName(name, pinnedAs: pin), repeat each arguments, take: take)
  }

  /// The step `name`, as `built(_:pinnedAs:_:take:)` adds one, taken by `awaiting`, which may
  /// suspend: what a step builder's typed method for an `async` requirement adds. Made for the
  /// macro's expansions, so it may change in any release.
  @_documentation(visibility: internal)
  public func built<each A: Argument>(
    _ name: String, pinnedAs pin: String, _ arguments: repeat each A,
    awaiting: @escaping (inout S, repeat (each A).Value) async throws -> Void
  ) -> Self {
    adding(StepName(name, pinnedAs: pin), repeat each arguments, awaiting: awaiting)
  }
}

/// A step's name, and how its pin spells it: by its name, `step("deposit", "alice", 1 as Int64)`,
/// or as the pin function `@StepBuilder` made for it, `BankingStep.deposit(to: "alice", amount: 1
/// as Int64)`.
struct StepName {
  let name: String
  /// The pin function that pins the step; nil for a step pinned by its name.
  let pin: PinFunction?
  /// Whether its one argument is a record, the step shown and pinned as that value.
  var record = false

  /// The step `name`, pinned by its name.
  init(_ name: String) {
    self.name = name
    pin = nil
  }

  /// The step `name`, pinned as a call of the compound name `pin`.
  init(_ name: String, pinnedAs pin: String) {
    self.name = name
    self.pin = PinFunction(pin)
  }

  /// The step `name` of steps as records, shown and pinned as its one argument.
  init(records name: String) {
    self.name = name
    pin = nil
    record = true
  }

  /// The step taking `arguments`, as a failure shows it and pins it.
  func said(_ arguments: [Any]) -> Said {
    if record, let value = arguments.first { return recordSaid(value) }
    guard let pin else { return Proptastic.said(name, arguments) }
    let source = Writer().all(arguments.map(pin.referencing)).map { sources in
      Spelled.items(open: pin.function + "(", items: pin.labeled(sources), close: ")")
    }
    return Said(
      shown: shownStep(name, arguments), source: source, byName: false,
      raw: shownStep(name, arguments, raw: true))
  }
}

/// A pin function `@StepBuilder` made, read from its compound name,
/// `BankingStep.deposit(to:amount:)`: the function, and each argument's label, nil for none.
struct PinFunction: Equatable {
  let function: String
  let labels: [String?]

  /// The function the compound name `compound` names, and its labels.
  init(_ compound: String) {
    let open = compound.firstIndex(of: "(") ?? compound.endIndex
    function = String(compound[..<open])
    let inner = compound[open...].dropFirst().dropLast()
    let written = inner.split(separator: ":", omittingEmptySubsequences: false).dropLast()
    labels = written.map { label in label == "_" ? nil : String(label) }
  }

  /// The type that holds the pin function, `BankingStep`, whose references to handles a typed pin
  /// takes.
  var owner: Substring {
    function[..<(function.lastIndex(of: ".") ?? function.startIndex)]
  }

  /// `argument` as a typed pin gives it: a handle by its step builder's reference,
  /// `BankingStep.account(1)`; anything else as it is.
  func referencing(_ argument: Any) -> Any {
    guard let handle = argument as? KeptHandle else { return argument }
    return Reference(handle: handle, owner: String(owner))
  }

  /// `arguments`, each after its label: `to: "alice"`, or as it is where there's none.
  func labeled(_ arguments: [Spelled]) -> [Spelled] {
    zip(labels, arguments).map { label, argument in
      label.map { label in .field(prefix: label + ": ", value: argument) } ?? argument
    }
  }
}

/// A handle as a typed pin names it, by the reference its step builder wrote:
/// `BankingStep.account(1)` (decision 105).
struct Reference: WritesItself {
  let handle: KeptHandle
  let owner: String

  var written: Spelled { .text("\(owner).\(handle.name)(\(handle.number))") }
}

/// A record step as a failure shows it, `deposit(to: "alice", amount: 1)`, and pins it, the value
/// as its source: an enum's case named with its type, `Operation.deposit(to: "alice", amount: 1 as
/// Int64)`, so the pin compiles where nothing says the type.
func recordSaid(_ value: Any) -> Said {
  var source = Writer().source(value)
  if Mirror(reflecting: value).displayStyle == .enum {
    source = source.map { spelled in qualified(spelled, by: typeName(value)) }
  }
  return Said(shown: shown(value), source: source, byName: false, raw: shown(value, raw: true))
}

/// An enum's case, `.buy` or `.card("x")`, named with its type, `Side.buy`.
func qualified(_ spelled: Spelled, by type: String) -> Spelled {
  guard case .items(let open, let items, let close) = spelled else {
    return .text(type + spelled.flat)
  }
  return .items(open: type + open, items: items, close: close)
}
