- **Steps written as an enum get tries for each case.** A stateful property makes 500 tries for
  each step it can take, but steps given as values, `steps(Accounts.init, any(Operation.self))`,
  counted as one step however many cases the enum has, so such a test made 1,000 tries where the
  same steps by name made 500 each. Each case its domain picks between now counts: an `@Arbitrary`
  enum's, `oneOf`'s parts, the cases among `elements`. A test of three or more makes more tries, so
  takes longer and can find a failure it missed; `.tries(…)` still wins. An enum whose `Arbitrary`
  is written by hand still counts as one.
