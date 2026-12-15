- **A pass's event says how sure it is, so `proptastic explain` can too.** Its `howSure` gives the
  tries or runs drawn at random, what they were (`tries`, `runs` or `threadedRuns`) and the bound
  the `how sure:` line rounds up, `1 - 0.05^(1/passed)`, as Java's and Rust's do (decision 61).
  Corpus entries, every value of `.exhaustively()` and the tries a `target` climbs aren't drawn at
  random, so they aren't counted, and a pass that drew none has no `howSure`. A followed model's
  or spec's `how sure:` line counts the same tries.
