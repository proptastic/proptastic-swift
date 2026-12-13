- **A property leaves its files: the manifest, its event, its counterexample and its corpus.** Each
  `check` records its line in `properties.json` once its examples pass, writes its last event to
  `events/`, saves the counterexample it found and replays it first next time, deleting it once it
  passes, and runs its corpus's entries among its tries. They go in `.build/proptastic` and
  `.proptastic/corpus` in the package's root, found from the `forAll(…)`'s source file, never the
  process's directory, and test processes take turns on the manifest under a file lock.
  `PROPTASTIC_DIR`, `PROPTASTIC_EVENTS`, `PROPTASTIC_REPLAY`, `PROPTASTIC_CORPUS` and
  `PROPTASTIC_CORPUS_RECORD` say where, and which.
