- **A crash's replay leaves no core dumps.** Each child process that replays a crashing try asks
  the system for no core dump, as it's run to trap again: on a system that writes one into the
  working directory, a shrink left a file per child in the package, and mutastic then ran
  mutants one at a time.
