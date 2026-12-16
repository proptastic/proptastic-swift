- **Steps as records, `steps(start, domain, take)`, and `.step` on typed steps.** Where the
  operations already exist as values, such as an enum's cases with their payloads,
  `steps(Accounts.init, operations()) { accounts, operation in operation.apply(to: &accounts) }`
  takes each step as one value of the domain. A failure shows each step as its value,
  `withdrawal(from: "alice", amount: 1)`, and pins the values, an enum's case named with its type
  so it compiles: `.example(Operation.withdrawal(from: "alice", amount: 1))`, with no note. A
  record step's precondition is its own, `try assume(…)` in `take`, so `.when` is refused there.
  And a hand-written `.step(…)` now follows `@StepBuilder`'s typed methods directly,
  `BankingSteps.steps { … }.deposit(…).step("audit") { … }`, as in Java, with no detour
  through `.steps`.
