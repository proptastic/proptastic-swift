- **A step given an empty `Dictionary` follows a TLA+ spec.** TLC prints an empty function as
  `<<>>`, as it prints an empty sequence, so an empty dictionary never matched the function in the
  spec's `last`. It does now.
