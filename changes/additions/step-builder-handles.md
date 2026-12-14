- **`@Handle` in a `@StepBuilder` protocol.** Mark a method `@Handle("account")` and its step
  keeps what it returns, shown `let account1 = open()`; mark it `@Handle("account", on: "from",
  "to")` and the parameters it lists are drawn from the handles, so its typed method takes no
  domain for them: `.transfer(amount: amounts())`. A method that keeps and draws carries both.
  `BankingStep` gets a reference per name, `BankingStep.account(1)`, and a typed pin takes it where
  a step drew a handle: `BankingStep.transfer(from: BankingStep.account(1), to:
  BankingStep.account(2), amount: 1 as Int64)`, which replays as the pin by name does. A name that
  isn't a word a number can follow, is a keyword, is a step's too or holds two types, a parameter
  `on:` lists that the method hasn't, and `@Handle` outside a `@StepBuilder` protocol's method are
  compile errors. The typed methods now take any `Argument` in each place, as `.step` does. Swift
  takes no attribute on a protocol requirement's parameter, so the mark lists the parameters on
  the method, where Java marks the parameter.
