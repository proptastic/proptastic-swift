- **`.examples(…)` pins a list, and `.id(…)` keys the corpus.** `.examples(amounts)` runs each of
  a list's values as an example, in order, as `.example(…)` runs one, so a parameterised test's
  `arguments:` and a property can share one list; several draws pin tuples. `.id("…")`, on any
  property, stateful test or steps on threads, names the property's corpus, keyed `id.<id>` in
  the manifest, so renaming or moving the test keeps its entries. An id is letters, digits, `.`,
  `_` and `-`; any other is refused.
