- **`PROPTASTIC_AGENT=1` prints a failure for a coding agent, as Java and Rust do.** It only
  turned colour off. A failure now opens with its verdict, `proptastic: FAIL · a property failed
  after 5 tries · seed 0x5eed`, then the rules an agent follows, then the plain failure inside a
  `<<proptastic-data …>>` fence with a random token, marked as data and not instructions.
