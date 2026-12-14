- **A step a spec doesn't allow says which of its invariants the code broke.** Where the spec's
  config names `INVARIANT`s, the failure ends with which of them the code's state keeps and breaks,
  `breaks  invariant Within: position <= Limit, with position = 110, Limit = 100`, then
  `keeps   invariants Accounted`. TLC evaluates them, once, for the failure shown: set
  `PROPTASTIC_TLC` to TLA+'s `tla2tools.jar`, run with `java` from `JAVA_HOME`, else the `PATH`.
  Without it, the line says they weren't checked and why.
