- **`PROPTASTIC_BUDGET` takes ISO-8601's durations, `PT2S` or `PT1M30S`, as Java's does.** It
  reads them as Java's `Duration.parse` does: days, hours, minutes and seconds, each signed or not,
  the seconds to nine decimals after a `.` or `,`, the letters in either case. A duration below
  zero, which Java takes and runs out at once, or too long to count in milliseconds, is refused,
  and the refusal now lists `PT2S` among what the budget takes. Before, Swift refused every ISO
  duration, so a budget Java's suites set stopped a Swift run.
