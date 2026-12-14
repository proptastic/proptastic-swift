- **The coverage-guided search's engine, ahead of `fuzz` arming it.** A search changes the inputs
  it kept as the other editions do (a choice changed as Java's `Mutations` changes one, a span
  deleted, duplicated, spliced or copied), keeps an input that reaches a feature none before it
  did, and puts the values the covered code compared with into the choices that draw them. What
  it kept goes to `.proptastic/fuzz/<name>/`, at most a cap of inputs, the least useful dropped
  first. Nothing runs it yet.
