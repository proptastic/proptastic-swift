- **A `.follows` the model's outcomes fail prints no pass line.** When an outcome never came up, or
  one `.unreachable` named did, the property failed saying so, then printed the pass's own line as
  well, `… passed 1,000 tries · this draws 99 values: .exhaustively() checks them all`, or
  `… passed every value, all 99`. It now prints only the failure.
