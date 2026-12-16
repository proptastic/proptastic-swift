- **`PROPTASTIC_PROFILE` is read.** Swift never read it, so a `pr` run made each property's own
  tries and wrote `"profile": "local"` to its manifest line and events. Now `pr` runs every corpus
  entry, then 10 random tries, or `PROPTASTIC_TRIES` of them; `nightly` makes 10 times each
  property's tries and adds each counterexample to the corpus unless `PROPTASTIC_CORPUS_RECORD`
  says `false`; and the files name the profile the run had, as Java and Rust do. A word that isn't
  `local`, `pr` or `nightly` is refused, saying which it takes.
