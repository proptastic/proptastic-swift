- **An example for every word.** Each word of the vocabulary now has an example in the doc
  comment of a declaration that spells it, from `forAll` to `bytes`, 104 listings in all, each run by the
  docs package's tests, and a test there fails on a word the contract lists with no example. The
  model examples follow the docs' own: the leap-year rule by `command(…)`, a TLA+ spec, and a
  Lean counter, which CI builds with the Lean `docs/models/lean` pins.
