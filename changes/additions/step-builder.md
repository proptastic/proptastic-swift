- **`@StepBuilder`, typed steps and typed pins from a protocol of steps.** Mark a protocol
  `@StepBuilder` (in the `ProptasticMacros` product) and beside `protocol Banking` you get
  `BankingSteps`, a typed method per method of the protocol that takes a domain per argument and
  calls that method on the state, `BankingSteps.steps { Bank() }.deposit(to: people(), amount:
  amounts())`, and `BankingStep`, whose static functions pin each step:
  `.example(BankingStep.deposit(to: "alice", amount: 1))`. A failure of typed steps pins them as
  `BankingStep`'s calls, with no note, so a renamed step breaks its pins at compile time; a pin by
  name, `step("deposit", …)`, replays the same run. A method that can't be a step is a compile
  error at its name saying why: overloaded, generic, `async`, past six arguments, named `steps`,
  `step`, `when` or `invariant`, or taking an argument that's variadic, `inout` or names `Self`.
