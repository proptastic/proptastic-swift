- **`Followed`, in Swift: the module a spec's graph is dumped from.** A stateful test follows a
  spec's graph by the history variable `last`, which records each step's action and arguments, and
  the spec's author needn't write it: `Followed` writes a module that extends the spec, declares
  `last`, and checks its `INIT` and `NEXT` with each action recording itself, and the module TLC
  dumps the graph from, which stops past 10,000 states. A `Next` must be actions joined by `\/`,
  each perhaps under `\E`; any other shape is refused, saying where.
