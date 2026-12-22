- **A counterexample leaves out what didn't matter, and says how draws relate.** After
  shrinking, each field of a struct or a tuple and each element of an array is tried at its
  simplest and drawn afresh; one the failure holds for whatever it is shows as `_`,
  `[_, _, 0]`, `Trade(symbol: _, buy: _, quantity: 2, priceInCents: 0x4000_0000)` (decision 192).
  A draw named with `.named(…)` that equals an earlier one of its type, is one more or one less,
  or is its negation, is said by it, `a = 0, b = a + 1`, where the failure holds whatever the
  earlier one is, and shrinking brings two such draws together where that is smaller
  (decision 193). The pin line keeps every value. `PROPTASTIC_REDRAWS=0` turns the checks off.
