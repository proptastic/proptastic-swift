- **A counterexample drawn by its type says which part didn't matter.** For an `@Arbitrary` type,
  `any([Line].self)` prints `[Line(quantity: _, gift: true)]` where only `gift` made it fail; it
  printed `quantity: 0`, as if that mattered too. A `domain(…)` already did this. Such a value also
  shrinks as a hand-written one does, so a few counterexamples may change (decision 108).
