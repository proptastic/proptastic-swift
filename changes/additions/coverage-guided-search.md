- **A coverage-guided search inside `check`, for `proptastic fuzz` to arm.** With
  `PROPTASTIC_FUZZ` naming a property, in tests built with sanitizer coverage, its `check` runs its
  examples and saved counterexample as ever, then searches in place of its random tries: from the
  inputs its last search kept and its corpus, until `PROPTASTIC_BUDGET` runs out, the tries
  `PROPTASTIC_TRIES` gives are made, a `STOP` line comes on stdin, or an input fails. A failure is
  shrunk and saved as any other, its header `failed after 859 tries of a search`; a search that
  finds nothing claims no pass. It says how it goes on stdout in protocol 1's answers, and keeps
  what it reached in `.proptastic/fuzz/`, at most `PROPTASTIC_FUZZ_KEEP` inputs a property.
  `PROPTASTIC_FUZZ_COVER` names the modules whose branches count, by default the test's own and
  the one it tests. A binary without coverage says `NOT-READY` and runs its tries.
