- **The statistics say how big the sized values came out.** Under the `classify` table, a `sizes`
  table gives each sized draw's 50th, 90th and 99th percentile size, and each kind of sized value
  inside it, `strings in basket`, as Java's and Rust's do (decision 100): a list's, set's or map's
  elements, a byte string's bytes and a string's Unicode scalars. It prints wherever the `classify`
  table does, and on a pass with `PROPTASTIC_STATISTICS=on` though it has no labels; the events
  record the same rows under `sizes`.
