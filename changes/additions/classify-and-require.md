- **`classify` and `require` say how often each case came up, and fail a run that rarely drew
  one.** Inside a check, `classify(basket.isEmpty, "empty")` counts the try under its label, and a
  failure prints the `classify` table under its report; `PROPTASTIC_STATISTICS=on` prints it on a
  pass too. `require(20, basket.count >= 20, "twenty items or more")` counts as `classify` does and
  asks for a share of the tries: the run draws more while it can't tell, doubling up to 64 times
  the tries, fails with no counterexample once the label is surely below nine tenths of what was
  asked, and passes saying its coverage is incomplete when it still can't tell, or fails then with
  `PROPTASTIC_INCOMPLETE=fail` (decisions 45 and 107). `PROPTASTIC_CERTAINTY` sets how sure a call
  must be, one in a billion unless said. Every line is Java's and Rust's, word for word, and the
  events record the counts under `statistics` and the labels still unsure under `incomplete`.
