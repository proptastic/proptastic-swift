- **A step's argument can be a value an earlier step kept, or drawn from the state.** `let
  accounts = handles("account", of: Account.self)`; inside a step, `accounts.keep(bank.open())`
  keeps one and `accounts.drop(account)` is done with one; in an argument's place,
  `.step("deposit", accounts, amounts()) { … }` draws one the run kept and hasn't dropped, the
  first kept the simplest, and skips the step while none is. A failure shows `let account1 =
  open()` then `deposit(account1, 5)`, and pins `step("deposit", handle("account", 1), 5 as
  Int64)`. `fromState { (purse: Purse) in integers(Int64.self).atLeast(1).atMost(purse.cents) }`
  draws from the domain the state gives once the step's `.when` holds, so every value drawn is
  one the step can take. Steps that take either are drawn as the try plays them, each taken once
  on the one state the try made; steps that take neither draw as before.
