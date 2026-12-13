- **`lists`, `sets`, `maps` and `optionals`.** Swift's `Array`, `Set`, `Dictionary` and
  `Optional`, smallest first, so a counterexample shrinks by dropping elements. Size one with
  `.ofSize(3)`, `.ofSize(atMost: 50)` or `.ofSize(atLeast: 1, atMost: 50)`, `.nonEmpty()` or
  `.averageSize(20)`; unsized, a collection holds up to 100 elements, about 7 on average. A set or
  map that can't reach its least size from its elements discards the try.
