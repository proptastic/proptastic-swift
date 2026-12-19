- **A stateful property makes 500 tries for each step it can take, and at least 1,000.** A bug in
  a stateful test needs a few steps in an order, and 100 tries seldom drew them: the guides' race
  of three orders, 100 tries found from fewer than half of seeds 1 to 20, and the 2,000 its four
  steps now make find it from every one (decision 185, S27). A property that says `.tries(n)`,
  `PROPTASTIC_TRIES` and the `pr` profile win as before, `nightly` makes ten times the new default,
  steps on threads keep 100, and a property of values keeps 100. What a seed draws is unchanged: a
  stateful property's first 100 tries are the ones it drew before, so every printed rerun line
  still reproduces its failure; the tries after them are new, and a property that calls `target()`
  begins its targeted tries later, a quarter of the way into its new count. A `.follows(spec(…))`
  pass now says it followed the spec on its new count of runs.
