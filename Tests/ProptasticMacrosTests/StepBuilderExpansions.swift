import SwiftDiagnostics
import SwiftSyntaxMacrosGenericTestSupport

// The sources the step builder's macro tests expand, and what each expands to, too long to sit in
// a test.

/// What `aProtocolGetsTypedStepsAndPinsBesideIt` expands.
let bankingSource = """
  @StepBuilder
  public protocol Banking: AnyObject {
    var total: Int64 { get }
    func deposit(to account: String, amount: Int64)
    mutating func withdraw(_ amount: Int64, from: String) throws -> Int64
    func audit(_: [String: Int64]) throws(AuditError)
    func close()
    static func open() -> Self
    init(named: String)
  }
  """

/// What it expands to.
let bankingExpanded = #"""
  public protocol Banking: AnyObject {
    var total: Int64 { get }
    func deposit(to account: String, amount: Int64)
    mutating func withdraw(_ amount: Int64, from: String) throws -> Int64
    func audit(_: [String: Int64]) throws(AuditError)
    func close()
    static func open() -> Self
    init(named: String)
  }

  /// The steps of `Banking`, a typed method for each, made by `@StepBuilder`: start them with
  /// `BankingSteps.steps { … }`, and run them with `forAll(…)`.
  public struct BankingSteps<S: Banking>: Proptastic.BuiltSteps {
      /// The steps the typed methods added.
      public let steps: Proptastic.Steps<S>
      /// Steps on a state from `start`, each try on a new one.
      public static func steps(_ start: @escaping () -> S) -> Self {
        Self(steps: Proptastic.steps(start))
      }
      /// The step `Banking.deposit(to:amount:)`, each argument drawn from its domain.
      public func deposit<D1: Proptastic.IntoDomain, D2: Proptastic.IntoDomain>(to account: D1, amount: D2) -> Self where D1.Value == String, D2.Value == Int64 {
        Self(steps: self.steps.built("deposit", pinnedAs: "BankingStep.deposit(to:amount:)", account, amount) {
          (state: inout S, account: String, amount: Int64) in
                state.deposit(to: account, amount: amount)
        })
      }
      /// The step `Banking.withdraw(_:from:)`, each argument drawn from its domain.
      public func withdraw<D1: Proptastic.IntoDomain, D2: Proptastic.IntoDomain>(_ amount: D1, from: D2) -> Self where D1.Value == Int64, D2.Value == String {
        Self(steps: self.steps.built("withdraw", pinnedAs: "BankingStep.withdraw(_:from:)", amount, from) {
          (state: inout S, amount: Int64, from: String) in
                _ = try state.withdraw(amount, from: from)
        })
      }
      /// The step `Banking.audit(_:)`, each argument drawn from its domain.
      public func audit<D1: Proptastic.IntoDomain>(_ argument1: D1) -> Self where D1.Value == [String: Int64] {
        Self(steps: self.steps.built("audit", pinnedAs: "BankingStep.audit(_:)", argument1) {
          (state: inout S, argument1: [String: Int64]) in
                try state.audit(argument1)
        })
      }
      /// The step `Banking.close()`, each argument drawn from its domain.
      public func close() -> Self {
        Self(steps: self.steps.built("close", pinnedAs: "BankingStep.close()") {
          (state: inout S) in
                state.close()
        })
      }
      /// The step before this is taken only when `holds` says the state allows it.
      public func when(_ holds: @escaping (S) -> Bool) -> Self {
        Self(steps: self.steps.when(holds))
      }
      /// What holds at the start and after every step, whatever ran.
      public func invariant(_ name: String, _ holds: @escaping (S) -> Bool) -> Self {
        Self(steps: self.steps.invariant(name, holds))
      }
  }

  /// One step of `Banking`, pinned, made by `@StepBuilder`: for `.example(…)`, as a failure's
  /// `pin it:` line writes it.
  public enum BankingStep {
      /// The step `Banking.deposit(to:amount:)`, pinned.
      public static func deposit(to account: String, amount: Int64) -> Proptastic.Step {
        Proptastic.step("deposit", account, amount)
      }
      /// The step `Banking.withdraw(_:from:)`, pinned.
      public static func withdraw(_ amount: Int64, from: String) -> Proptastic.Step {
        Proptastic.step("withdraw", amount, from)
      }
      /// The step `Banking.audit(_:)`, pinned.
      public static func audit(_ argument1: [String: Int64]) -> Proptastic.Step {
        Proptastic.step("audit", argument1)
      }
      /// The step `Banking.close()`, pinned.
      public static func close() -> Proptastic.Step {
        Proptastic.step("close")
      }
  }
  """#

/// What `theGeneratedNamesShadowNoneOfTheProtocols` expands.
let shadowingSource = """
  @StepBuilder
  protocol S {
    func move(state: D1, to S_: [S], _: D2)
  }
  """

/// What it expands to.
let shadowingExpanded = #"""
  protocol S {
    func move(state: D1, to S_: [S], _: D2)
  }

  /// The steps of `S`, a typed method for each, made by `@StepBuilder`: start them with
  /// `SSteps.steps { … }`, and run them with `forAll(…)`.
  struct SSteps<S__: S>: Proptastic.BuiltSteps {
      /// The steps the typed methods added.
      let steps: Proptastic.Steps<S__>
      /// Steps on a state from `start`, each try on a new one.
      static func steps(_ start: @escaping () -> S__) -> Self {
        Self(steps: Proptastic.steps(start))
      }
      /// The step `S.move(state:to:_:)`, each argument drawn from its domain.
      func move<D1_: Proptastic.IntoDomain, D2_: Proptastic.IntoDomain, D3: Proptastic.IntoDomain>(state: D1_, to S_: D2_, _ argument3: D3) -> Self where D1_.Value == D1, D2_.Value == [S], D3.Value == D2 {
        Self(steps: self.steps.built("move", pinnedAs: "SStep.move(state:to:_:)", state, S_, argument3) {
          (state_: inout S__, state: D1, S_: [S], argument3: D2) in
                state_.move(state: state, to: S_, argument3)
        })
      }
      /// The step before this is taken only when `holds` says the state allows it.
      func when(_ holds: @escaping (S__) -> Bool) -> Self {
        Self(steps: self.steps.when(holds))
      }
      /// What holds at the start and after every step, whatever ran.
      func invariant(_ name: String, _ holds: @escaping (S__) -> Bool) -> Self {
        Self(steps: self.steps.invariant(name, holds))
      }
  }

  /// One step of `S`, pinned, made by `@StepBuilder`: for `.example(…)`, as a failure's
  /// `pin it:` line writes it.
  enum SStep {
      /// The step `S.move(state:to:_:)`, pinned.
      static func move(state: D1, to S_: [S], _ argument3: D2) -> Proptastic.Step {
        Proptastic.step("move", state, S_, argument3)
      }
  }
  """#

/// What `eachMethodThatCantBeAStepIsRefusedAtItsName` expands.
let oddSource = """
  @StepBuilder
  protocol Odd {
    func twice(count: UInt8)
    func twice(count: UInt64)
    func when()
    func steps()
    func later() async
    func generic<T>(value: T)
    func many(a: Int, b: Int, c: Int, d: Int, e: Int, f: Int, g: Int)
    func several(_ values: Int...)
    func changing(_ value: inout Int)
    func owned(_ value: borrowing Int)
    func same(as other: Self)
    func nested(_ others: [Self])
    func fine(value: Int)
  }
  """

/// What it expands to: nothing beside it.
let oddExpanded = String(oddSource.split(separator: "\n", maxSplits: 1)[1])

/// What it says, at each method's name.
var oddRefusals: [DiagnosticSpec] {
  [
    DiagnosticSpec(
      message: "two steps called twice: a pin names a step by its name", line: 4, column: 8),
    DiagnosticSpec(
      message: "a step can't be called when: OddSteps has a method of that name already", line: 5,
      column: 8),
    DiagnosticSpec(
      message: "a step can't be called steps: OddSteps has a method of that name already", line: 6,
      column: 8),
    DiagnosticSpec(
      message: "a step can't be async: proptastic takes each step as it's drawn, without waiting",
      line: 7, column: 8),
    DiagnosticSpec(
      message: "a step can't be generic: each argument is drawn from a typed domain", line: 8,
      column: 8),
    DiagnosticSpec(
      message: "a step takes at most 6 arguments, as .step(…) does", line: 9, column: 8),
    DiagnosticSpec(
      message: "a step's argument can't be variadic: write it as an array, which is drawn",
      line: 10, column: 8),
    DiagnosticSpec(
      message: "a step's argument can't be inout: each is drawn, and given as a value", line: 11,
      column: 8),
    DiagnosticSpec(
      message: "a step's argument can't be borrowing: each is drawn, and given as a value",
      line: 12, column: 8),
    DiagnosticSpec(
      message:
        "a step's argument can't name Self: the steps are for any state that conforms to Odd",
      line: 13, column: 8),
    DiagnosticSpec(
      message:
        "a step's argument can't name Self: the steps are for any state that conforms to Odd",
      line: 14, column: 8),
  ]
}

/// What every refusal of `@StepBuilder` is identified as.
let stepBuilderID = MessageID(domain: "Proptastic", id: "StepBuilder")
