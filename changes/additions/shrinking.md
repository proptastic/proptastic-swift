- **A failure shrinks to the smallest input that fails the same way.** The shrinker is Java's
  and Rust's, pass for pass, so a failure shrinks through the same candidates to the same
  choices in every edition (decision 176): it deletes, gathers, zeroes, sorts and lowers whole
  elements, entries and fields by the spans each draw records (decision 108), and an edge
  shrinks as the plain value it is (decision 80). A smaller input that fails another way, a
  thrown error of another type or an issue of another shape and place, is another bug and is
  never kept (E29). A failing input is run again first: one that passes is reported as flaky,
  `counterexample:` with a `! flaky:` line, and isn't shrunk. `PROPTASTIC_SHRINK=false` reports
  it as found.
