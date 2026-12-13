- **`doubles()` and `floats()`.** A try draws a whole number first, then one with sixteenths,
  then anything in range, so a counterexample shrinks to the plainest number that fails. Unbounded,
  they also draw NaN, the infinities, -0.0 and the smallest subnormal; `.finite()` and any bound
  (`.atLeast`, `.atMost`, `.greaterThan`, `.lessThan`) leave those out. One try in 16 draws one of
  the edges in range where money, rounding and printing break, such as 0.1, 4.35 and 2^53.
