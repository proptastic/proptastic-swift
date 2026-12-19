- **A stateful test's pass no longer hints `.exhaustively()`.** Steps over few values, such as one
  step with no arguments, passed with `this draws 51 values: .exhaustively() checks them all`,
  which a stateful test has no `.exhaustively()` to take; it says nothing, as Java's does.
