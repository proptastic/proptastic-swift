- **`Models.build()` builds the Lean models when `PROPTASTIC_TLC` isn't set.** It threw at the
  first TLA+ spec, so a package with both never built its Lean models without TLC. It now builds
  them, prints what Lake said, and then fails, saying to set `PROPTASTIC_TLC`.
