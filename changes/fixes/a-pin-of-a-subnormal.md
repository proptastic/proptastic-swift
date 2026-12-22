- **A pin of a subnormal number compiles without a warning.** A failing `Float` under about 1.2e-38
  was pinned as `1e-45 as Float`, a literal swiftc warns "underflows and loses precision", so the
  pin didn't build where warnings are errors. A `Double` under about 2.2e-308 did the same on Intel.
  They're written `Float("1e-45")!` and `Double("5e-324")!` now, the same numbers read from their
  text.
