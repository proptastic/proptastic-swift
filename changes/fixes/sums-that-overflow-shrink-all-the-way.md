- **Large numbers that overflow when added shrink to the smallest pair.** Two `UInt64`s whose sum
  goes past `UInt64.max` could stop at two huge numbers, as shrinking ran out of tries on small
  gains. It now ends at `1, UInt64.max`, whichever seed found it. Such a failure's counterexample
  changes, and so does its id (decision 212).
