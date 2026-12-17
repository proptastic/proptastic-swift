- **`PROPTASTIC_LOG`, `PROPTASTIC_CORPUS_MATRIX` and `PROPTASTIC_CORPUS_REKEY` are read.** With
  `PROPTASTIC_LOG` naming a file, each property run appends a tab-separated line to it, as Java's
  and Rust's do: its class and signature, `recording` or `-`, `passed`, `budget` or `failed`, its
  tries and the corpus entries among them, where a failing try came from (`corpus:<entry>`,
  `every`, `targeted` or `random`), its microseconds, then its corpus's key, entries and stale
  entries. On a mutant's run, with `PROPTASTIC_CORPUS_MATRIX` naming a file and
  `PROPTASTIC_MUTANT` the mutant, every corpus entry is tried against the mutant first and a line
  appended for each, its key, hash, mutant, `caught`, `passed` or `discarded`, and `stale` or
  `fresh`, the record `proptastic corpus --prune` keeps a minimal cover from. With
  `PROPTASTIC_CORPUS_REKEY=true`, as `corpus --prune` sets it, each stale entry whose choices still
  draw the same input under the domains as they are now is written again under them, so it's
  kept (decision 58). Before, Swift read none of them, so mutastic couldn't measure a Swift run
  and `corpus --prune` dropped every stale Swift entry.
