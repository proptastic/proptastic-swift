- **A seed that isn't one is refused with the line that runs the test with the seed meant.**
  `PROPTASTIC_SEED=12345` said only `PROPTASTIC_SEED=0x12345`. It now says the test's own rerun
  line, `PROPTASTIC_SEED=0x12345 swift test --filter '…'`, with the settings that shaped the run,
  or the CLI's under `PROPTASTIC_COMMANDS=proptastic`, as Java and Rust do; the variable alone
  where the host can't be told.
