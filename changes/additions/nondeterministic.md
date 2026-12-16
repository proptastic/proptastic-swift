- **A run warns when the same choices give another outcome.** Shrinking, replay, pins and the
  corpus all take a property's outcome to follow from its choices. Once a run passes, up to 10 of
  its random tries, spread over them, run again from their own choices, and while shrinking every
  10th candidate, up to 10, runs twice; the first that does something else is warned of on stderr,
  `nondeterministic`, and the run passes or fails as it would have, as Java's and Rust's do
  (decision 160). `.allow("nondeterministic", "why")` turns it off for a property whose check
  counts or collects what it's given, which sees those tries twice. A property that follows a
  model isn't run again, as its outcomes would count twice.
