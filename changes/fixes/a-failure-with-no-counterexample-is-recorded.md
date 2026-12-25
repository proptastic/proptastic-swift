- **A property that fails with no counterexample is recorded.** One that failed a health check,
  gave up, or never reached a case it had to check wrote no event, so a tool saw nothing, or the
  event of an earlier run. It now writes `property-inconclusive`, with why, how far the tries got
  and the whole message, which `proptastic run` shows as a failed property.
