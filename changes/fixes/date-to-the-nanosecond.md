- **A `Date` counterexample shows its fraction of a second.** It was shown as Foundation describes
  it, to the second, so a counterexample a nanosecond past midnight read as midnight, though its
  pin line held `1e-09`. A `Date` now shows as `java.time` writes an instant, in UTC to the
  nanosecond, its fraction in threes as it needs them: `2001-01-01T00:00:00.000000001Z`.
