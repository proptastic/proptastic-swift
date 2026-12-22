- **A pin of a subnormal `Float` compiles without a warning.** A failing input under about 1.2e-38
  was pinned as `1e-45 as Float`, a literal swiftc warns "underflows and loses precision", so the
  pin didn't build where warnings are errors. It's written `Float("1e-45")!` now, the same number
  read from its text. A `Double` gives no such warning and keeps its literal.
