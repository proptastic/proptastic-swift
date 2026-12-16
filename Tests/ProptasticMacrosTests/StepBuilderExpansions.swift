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
    func settle(_ account: String) async throws -> Int64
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
    func settle(_ account: String) async throws -> Int64
    func close()
    static func open() -> Self
    init(named: String)
  }

  /// The steps of `Banking`, a typed method for each, made by `@StepBuilder`: start them with
  /// `BankingSteps.steps { … }`, and run them with `forAll(…)`.
  public struct BankingSteps<S: Banking>: Proptastic.BuiltSteps {
      /// The steps the typed methods added.
      public let steps: Proptastic.Steps<S>
      /// Steps holding `steps`, as each typed method and a hand-written `.step` return them.
      public init(steps: Proptastic.Steps<S>) {
        self.steps = steps
      }
      /// Steps on a state from `start`, each try on a new one.
      public static func steps(_ start: @escaping () -> S) -> Self {
        Self(steps: Proptastic.steps(start))
      }
      /// The step `Banking.deposit(to:amount:)`, each argument drawn from its domain or its handles.
      public func deposit<D1: Proptastic.Argument, D2: Proptastic.Argument>(to account: D1, amount: D2) -> Self where D1.Value == String, D2.Value == Int64 {
        Self(steps: self.steps.built("deposit", pinnedAs: "BankingStep.deposit(to:amount:)", account, amount) {
          (state: inout S, account: String, amount: Int64) in
                state.deposit(to: account, amount: amount)
        })
      }
      /// The step `Banking.withdraw(_:from:)`, each argument drawn from its domain or its handles.
      public func withdraw<D1: Proptastic.Argument, D2: Proptastic.Argument>(_ amount: D1, from: D2) -> Self where D1.Value == Int64, D2.Value == String {
        Self(steps: self.steps.built("withdraw", pinnedAs: "BankingStep.withdraw(_:from:)", amount, from) {
          (state: inout S, amount: Int64, from: String) in
                _ = try state.withdraw(amount, from: from)
        })
      }
      /// The step `Banking.audit(_:)`, each argument drawn from its domain or its handles.
      public func audit<D1: Proptastic.Argument>(_ argument1: D1) -> Self where D1.Value == [String: Int64] {
        Self(steps: self.steps.built("audit", pinnedAs: "BankingStep.audit(_:)", argument1) {
          (state: inout S, argument1: [String: Int64]) in
                try state.audit(argument1)
        })
      }
      /// The step `Banking.settle(_:)`, each argument drawn from its domain or its handles.
      public func settle<D1: Proptastic.Argument>(_ account: D1) -> Self where D1.Value == String {
        Self(steps: self.steps.built("settle", pinnedAs: "BankingStep.settle(_:)", account, awaiting: {
          (state: inout S, account: String) in
                    _ = try await state.settle(account)
        }))
      }
      /// The step `Banking.close()`, each argument drawn from its domain or its handles.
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
      /// The step `Banking.settle(_:)`, pinned.
      public static func settle(_ account: String) -> Proptastic.Step {
        Proptastic.step("settle", account)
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
      /// Steps holding `steps`, as each typed method and a hand-written `.step` return them.
      init(steps: Proptastic.Steps<S__>) {
        self.steps = steps
      }
      /// Steps on a state from `start`, each try on a new one.
      static func steps(_ start: @escaping () -> S__) -> Self {
        Self(steps: Proptastic.steps(start))
      }
      /// The step `S.move(state:to:_:)`, each argument drawn from its domain or its handles.
      func move<D1_: Proptastic.Argument, D2_: Proptastic.Argument, D3: Proptastic.Argument>(state: D1_, to S_: D2_, _ argument3: D3) -> Self where D1_.Value == D1, D2_.Value == [S], D3.Value == D2 {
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
      message: "a step can't be generic: each argument is drawn from a typed domain", line: 7,
      column: 8),
    DiagnosticSpec(
      message: "a step takes at most 6 arguments, as .step(…) does", line: 8, column: 8),
    DiagnosticSpec(
      message: "a step's argument can't be variadic: write it as an array, which is drawn",
      line: 9, column: 8),
    DiagnosticSpec(
      message: "a step's argument can't be inout: each is drawn, and given as a value", line: 10,
      column: 8),
    DiagnosticSpec(
      message: "a step's argument can't be borrowing: each is drawn, and given as a value",
      line: 11, column: 8),
    DiagnosticSpec(
      message:
        "a step's argument can't name Self: the steps are for any state that conforms to Odd",
      line: 12, column: 8),
    DiagnosticSpec(
      message:
        "a step's argument can't name Self: the steps are for any state that conforms to Odd",
      line: 13, column: 8),
  ]
}

/// What every refusal of `@StepBuilder` is identified as.
let stepBuilderID = MessageID(domain: "Proptastic", id: "StepBuilder")

/// What `aMarkedStepKeepsWhatItReturnsAndDrawsWhatItLists` expands.
let accountsSource = """
  @StepBuilder
  protocol Accounts {
    @Handle("account") func open() throws -> Account
    @Handle("account", on: "from", "to") func transfer(from: Account, to: Account, amount: Int64)
    @Handle("account") @Handle("account", on: "from")
    func split(from: Account, _ share: Int64) -> Account
    @Handle("card") func issue() -> Card
  }
  """

/// What it expands to.
let accountsExpanded = #"""
  protocol Accounts {
    func open() throws -> Account
    func transfer(from: Account, to: Account, amount: Int64)

    func split(from: Account, _ share: Int64) -> Account
    func issue() -> Card
  }

  /// The steps of `Accounts`, a typed method for each, made by `@StepBuilder`: start them with
  /// `AccountsSteps.steps { … }`, and run them with `forAll(…)`.
  struct AccountsSteps<S: Accounts>: Proptastic.BuiltSteps {
      /// The steps the typed methods added.
      let steps: Proptastic.Steps<S>
      /// Steps holding `steps`, as each typed method and a hand-written `.step` return them.
      init(steps: Proptastic.Steps<S>) {
        self.steps = steps
      }
      /// Steps on a state from `start`, each try on a new one.
      static func steps(_ start: @escaping () -> S) -> Self {
        Self(steps: Proptastic.steps(start))
      }
      /// The step `Accounts.open()`, each argument drawn from its domain or its handles.
      func open() -> Self {
        Self(steps: self.steps.built("open", pinnedAs: "AccountsStep.open()") {
          (state: inout S) in
                try Proptastic.handles("account", of: Account.self).keep(state.open())
        })
      }
      /// The step `Accounts.transfer(from:to:amount:)`, each argument drawn from its domain or its handles.
      func transfer<D1: Proptastic.Argument>(amount: D1) -> Self where D1.Value == Int64 {
        Self(steps: self.steps.built("transfer", pinnedAs: "AccountsStep.transfer(from:to:amount:)", Proptastic.handles("account", of: Account.self), Proptastic.handles("account", of: Account.self), amount) {
          (state: inout S, from: Account, to: Account, amount: Int64) in
                state.transfer(from: from, to: to, amount: amount)
        })
      }
      /// The step `Accounts.split(from:_:)`, each argument drawn from its domain or its handles.
      func split<D1: Proptastic.Argument>(_ share: D1) -> Self where D1.Value == Int64 {
        Self(steps: self.steps.built("split", pinnedAs: "AccountsStep.split(from:_:)", Proptastic.handles("account", of: Account.self), share) {
          (state: inout S, from: Account, share: Int64) in
                Proptastic.handles("account", of: Account.self).keep(state.split(from: from, share))
        })
      }
      /// The step `Accounts.issue()`, each argument drawn from its domain or its handles.
      func issue() -> Self {
        Self(steps: self.steps.built("issue", pinnedAs: "AccountsStep.issue()") {
          (state: inout S) in
                Proptastic.handles("card", of: Card.self).keep(state.issue())
        })
      }
      /// The step before this is taken only when `holds` says the state allows it.
      func when(_ holds: @escaping (S) -> Bool) -> Self {
        Self(steps: self.steps.when(holds))
      }
      /// What holds at the start and after every step, whatever ran.
      func invariant(_ name: String, _ holds: @escaping (S) -> Bool) -> Self {
        Self(steps: self.steps.invariant(name, holds))
      }
  }

  /// One step of `Accounts`, pinned, made by `@StepBuilder`: for `.example(…)`, as a failure's
  /// `pin it:` line writes it.
  enum AccountsStep {
      /// The step `Accounts.open()`, pinned.
      static func open() -> Proptastic.Step {
        Proptastic.step("open")
      }
      /// The step `Accounts.transfer(from:to:amount:)`, pinned.
      static func transfer(from: Proptastic.KeptHandle, to: Proptastic.KeptHandle, amount: Int64) -> Proptastic.Step {
        Proptastic.step("transfer", from, to, amount)
      }
      /// The step `Accounts.split(from:_:)`, pinned.
      static func split(from: Proptastic.KeptHandle, _ share: Int64) -> Proptastic.Step {
        Proptastic.step("split", from, share)
      }
      /// The step `Accounts.issue()`, pinned.
      static func issue() -> Proptastic.Step {
        Proptastic.step("issue")
      }
      /// The `number`th of the handles "account" the run kept, from 1, as a pin names it.
      static func account(_ number: Int) -> Proptastic.KeptHandle {
        Proptastic.handle("account", number)
      }
      /// The `number`th of the handles "card" the run kept, from 1, as a pin names it.
      static func card(_ number: Int) -> Proptastic.KeptHandle {
        Proptastic.handle("card", number)
      }
  }
  """#

/// What `eachMarkThatCantBeIsRefusedAtItsName` expands.
let oddHandlesSource = """
  @StepBuilder
  protocol Odd {
    @Handle("account") func open()
    @Handle("account") @Handle("other") func twice() -> Int
    @Handle("account", on: "form") func typo(from: Int)
    @Handle("account", on: "from", "from") func again(from: Int)
    @Handle(name) func unnamed() -> Int
    @Handle func bare() -> Int
    @Handle("1st") func first() -> Int
    @Handle("for") func keyword() -> Int
    @Handle("fine") func ok() -> Int
    @Handle("fine") func other() -> String
    @Handle("keyword") func clash() -> Int
  }
  """

/// What it expands to: nothing beside it.
let oddHandlesExpanded = """
  protocol Odd {
    func open()
    func twice() -> Int
    func typo(from: Int)
    func again(from: Int)
    func unnamed() -> Int
    func bare() -> Int
    func first() -> Int
    func keyword() -> Int
    func ok() -> Int
    func other() -> String
    func clash() -> Int
  }
  """

/// What it says, at each mark.
var oddHandlesRefusals: [DiagnosticSpec] {
  [
    refusal(
      "@Handle(\"account\") keeps what a step returns, and open returns nothing", 3, 11),
    refusal(
      "a step keeps what it returns as one handles: mark it with one @Handle(\"…\")", 4, 30),
    refusal(
      "typo has no parameter called form: on: lists the parameters drawn from handles", 5, 26),
    refusal(
      "from is drawn from handles twice: list it once", 6, 34),
    refusal(
      "@Handle takes the handles' name, and the parameters drawn from them, as string literals: @Handle(\"account\", on: \"from\")",
      7, 11),
    refusal(
      "@Handle takes the handles' name, and the parameters drawn from them, as string literals: @Handle(\"account\", on: \"from\")",
      8, 3),
    refusal(
      "handles are named as a word a number can follow, such as \"account\": \"1st\"", 9, 11),
    refusal(
      "handles can't be called for: their reference, for(1), is a function", 10, 11),
    refusal(
      "the handles \"fine\" hold Int and String: give each name one type", 12, 11),
    refusal(
      "a step is called keyword too: the handles' reference, keyword(1), takes the step's name", 13,
      11),
  ]
}

/// What `aMarkOutsideAStepBuildersMethodIsRefused` expands where a property is marked.
let markedPropertyExpanded = #"""
  protocol Bank {
    var total: Int { get }
    func pay()
  }

  /// The steps of `Bank`, a typed method for each, made by `@StepBuilder`: start them with
  /// `BankSteps.steps { … }`, and run them with `forAll(…)`.
  struct BankSteps<S: Bank>: Proptastic.BuiltSteps {
      /// The steps the typed methods added.
      let steps: Proptastic.Steps<S>
      /// Steps holding `steps`, as each typed method and a hand-written `.step` return them.
      init(steps: Proptastic.Steps<S>) {
        self.steps = steps
      }
      /// Steps on a state from `start`, each try on a new one.
      static func steps(_ start: @escaping () -> S) -> Self {
        Self(steps: Proptastic.steps(start))
      }
      /// The step `Bank.pay()`, each argument drawn from its domain or its handles.
      func pay() -> Self {
        Self(steps: self.steps.built("pay", pinnedAs: "BankStep.pay()") {
          (state: inout S) in
                state.pay()
        })
      }
      /// The step before this is taken only when `holds` says the state allows it.
      func when(_ holds: @escaping (S) -> Bool) -> Self {
        Self(steps: self.steps.when(holds))
      }
      /// What holds at the start and after every step, whatever ran.
      func invariant(_ name: String, _ holds: @escaping (S) -> Bool) -> Self {
        Self(steps: self.steps.invariant(name, holds))
      }
  }

  /// One step of `Bank`, pinned, made by `@StepBuilder`: for `.example(…)`, as a failure's
  /// `pin it:` line writes it.
  enum BankStep {
      /// The step `Bank.pay()`, pinned.
      static func pay() -> Proptastic.Step {
        Proptastic.step("pay")
      }
  }
  """#
