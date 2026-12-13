- **Stateful tests: `steps { … }`, `.step`, `.when` and `.invariant`.** `forAll(steps).check()`
  takes the steps each try draws, at most 50, on a new state from `steps { … }`, each `.step` a
  name, a domain for each of none to six arguments and a closure over the state as `inout`; a
  step whose `.when` doesn't hold, or that skips itself with `try assume(…)`, is skipped. Every
  invariant is checked at the start and after each step. A failure leads with `invariant "never
  in debt" broke after step 1: spend(1)`, or with a step's own failure and `step 1 failed:
  spend(1)` under it, `threw` for a step that threw, named by the error's type and its
  `description`; then `shrunk steps:` numbered, the state after the last when it's
  `CustomStringConvertible` or `CustomDebugStringConvertible`, and `pin it:`
  `.example(step("spend", 1 as Int64))`. A broken invariant is keyed on its name, so shrinking
  never trades it for another.
