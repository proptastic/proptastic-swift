- **A spec too big for a graph is followed by TLC traces.** With no `models/tla/<name>.dot` but
  the spec's module and config beside where it goes, `.follows(spec(…))` keeps each run's steps;
  once the runs are done, each distinct step goes to TLC once, at the config's constants, in one
  job. If TLC doesn't allow one, the runs run again, each step judged as it's taken, so the first
  run that took it fails at that step, as the graph would have, and shrinks as any failure does.
  The state must give every variable the spec declares, and only those; a value past TLC's 32-bit
  integers leaves the model. A pass reads `(TLC traces: 673 steps, 16 distinct)`, and without
  `PROPTASTIC_TLC` it says the steps weren't checked.
