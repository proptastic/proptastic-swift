- **A run checks that its domains draw what the check can use, and `.allow` says when that's
  fine.** Over its first 100 random draws, a run fails with no counterexample when more than 3 in
  4 of its tries were discarded or of the values its filters drew were rejected (`filter`), or more
  than 1 in 4 draws took over 10,000 choices (`large`); it warns on stderr when drawing them took
  over a second, naming costly work in `map`, `filter` or `flatMap` first (`slow`), as Java and
  Rust do (decision 46). `.allow("filter", "why")`, on a property, steps or steps on threads, says
  a check is fine for it, and refuses a name that isn't one.
