- **A failure under a strict filter shrinks to the least value the filter keeps.**
  `integers(Int32.self).filter { $0 % 10 == 0 }` failing over 100 could stop at `150`, or in the
  millions, where `110` fails too, as a value the filter rejected read to the shrinker as a pass.
  Once the other passes are stuck, each value a filter drew is now lowered by a binary search whose
  candidates draw the filter's attempt again after them, one higher each time, so one run finds the
  least value at or above a candidate the filter keeps. It reaches `110` alone or in a list, as the
  Java edition does, through the same candidates (decision 183). A filter that keeps fewer than one
  value in a hundred can still stop short. A seed draws the same inputs as before, but under a
  filter the counterexample it shrinks to, its pin line and the counterexample it saves can differ.
