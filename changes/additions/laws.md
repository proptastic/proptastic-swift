- **`checkEquals()` and `checkOrdering(…)` check equality's and an order's laws.** They end a
  one-draw chain, as `check` does, and draw three values, `a`, `b` and `c`: `b` again from `a`'s
  choices one try in 4 and near it one in 4, `c` from `b` the same way, so equal and nearly equal
  values meet (decisions 150, 151, 171 and 172). `checkEquals()` checks `reflexive`, `symmetric`,
  `transitive` and `hash`; `checkOrdering(_:)` takes a `SortComparator`, and `checkOrdering()`
  the values' own order, and checks `reflexive`, `antisymmetric` and `transitive`, warning on
  stderr where the order disagrees with `==`. A failure pins as `.example(a, b, c)`.
