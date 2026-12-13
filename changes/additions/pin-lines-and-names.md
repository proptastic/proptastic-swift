- **A failure's pin line, draw names, `.writtenAs(…)` and a stable order for sets and
  dictionaries.** After the counterexample, `pin it:` gives the line that keeps it as an example,
  in Swift's own literals so it compiles where it's pasted: `.example([0, 0])`, `50 as Int64`,
  `Int64.min`, `Double.nan`, `Set([1, 2])`, `Optional(5)`, `Order(held: 0)`, `.buy`, and bytes in
  hex, `[0xCA, 0xFE] as [UInt8]`, as the counterexample line now shows them too. A value Swift
  can't write pins the seed instead, `.seed(0x…)  // no source form for this input`, unless its
  domain says how with `.writtenAs { money in "Money(cents: \(money.cents))" }`. `.named("low")`
  names a draw, `low = 1` on the counterexample line and `/* low */` before its value in a pin of
  several, since a closure's parameter names can't be read at run time. A set's items and a
  dictionary's entries are shown and pinned in a stable order, by how each is shown, runs of
  digits by their value, and infinities and not-a-number print `Infinity`, `-Infinity` and `NaN`.
